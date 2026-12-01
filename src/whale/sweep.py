"""Sweep ENA for public sequencing projects of the configured species and write registry/backlog.tsv.

Queries the ENA Portal Search API (`result=read_run`) for `tax_eq(<ncbi_taxid>)`,
groups runs by BioProject accession, classifies assay chemistry across DNA
methylation, RNA-seq, WGS/population genomics, RAD-seq, and chromatin assays,
detects multi-omic BioProjects (e.g., methylation + RNA-seq or WGS + RNA-seq),
and formats a backlog TSV compatible with `whale backlog` and `whale build-dashboard`.
"""
from __future__ import annotations

import csv
import io
import urllib.parse
from collections import defaultdict
from datetime import date
from pathlib import Path

from whale.net import get_text
from whale.species import SpeciesError, taxid

ENA_SEARCH = "https://www.ebi.ac.uk/ena/portal/api/search"
SWEEP_FIELDS = [
    "study_accession",
    "secondary_study_accession",
    "study_title",
    "run_accession",
    "library_strategy",
    "library_selection",
    "library_layout",
    "fastq_bytes",
    "scientific_name",
    "tax_id",
    "first_public",
]
BACKLOG_COLUMNS = [
    "accession",
    "suggested_study_id",
    "chemistry",
    "runs",
    "fastq_gb",
    "paired_rnaseq",
    "suggested_profile",
    "source",
    "notes",
]

# Priority when choosing the primary chemistry row for a multi-assay BioProject.
CHEMISTRY_PRIORITY = {
    "wgbs": 1,
    "emseq": 1,
    "pbat": 1,
    "rrbs": 2,
    "bs_capture": 2,
    "medip": 3,
    "mbd": 3,
    "wgs": 4,
    "poolseq": 4,
    "lcwgs": 5,
    "radseq": 6,
    "atacseq": 7,
    "chipseq": 7,
    "rnaseq": 8,
}


def sweep_url(target_taxid: str) -> str:
    query = urllib.parse.urlencode(
        {
            "result": "read_run",
            "query": f"tax_eq({target_taxid})",
            "fields": ",".join(SWEEP_FIELDS),
            "format": "tsv",
            "limit": "0",
        }
    )
    return f"{ENA_SEARCH}?{query}"


def _get(url: str) -> str:
    return get_text(url, timeout=180)


def fetch_ena_runs(target_taxid: str) -> list[dict[str, str]]:
    text = _get(sweep_url(target_taxid))
    if not text.strip():
        return []
    reader = csv.DictReader(io.StringIO(text), delimiter="\t")
    return list(reader)


def _pick_bioproject(row: dict[str, str]) -> str:
    for col in ("secondary_study_accession", "study_accession"):
        val = (row.get(col) or "").strip()
        for part in val.replace(";", ",").split(","):
            part = part.strip()
            if part.startswith("PRJ"):
                return part
    return (row.get("study_accession") or row.get("secondary_study_accession") or "").strip()


def infer_chemistry(strategy: str, selection: str = "", title: str = "") -> str | None:
    """Map ENA library_strategy + selection + study_title to a controlled assay_chemistry term."""
    strat = (strategy or "").strip().lower()
    sel = (selection or "").strip().lower()
    t = (title or "").strip().lower()

    if strat == "bisulfite-seq":
        if "rrbs" in t or "reduced representation" in t or "reduced representation" in sel:
            return "rrbs"
        if "em-seq" in t or "emseq" in t or "enzymatic methyl" in t:
            return "emseq"
        if "pbat" in t:
            return "pbat"
        if "capture" in t or "hybrid selection" in sel:
            return "bs_capture"
        return "wgbs"
    if strat == "medip-seq":
        return "medip"
    if strat == "mbd-seq":
        return "mbd"
    if strat in ("rna-seq", "mrna-seq", "ncrna-seq", "ribo-seq", "ssrna-seq", "est"):
        return "rnaseq"
    if strat == "wgs":
        if "pool-seq" in t or "poolseq" in t or "pooled" in t:
            return "poolseq"
        if "low-coverage" in t or "low coverage" in t or "lcwgs" in t:
            return "lcwgs"
        if "rad" in t or "ddrad" in t or "gbs" in t:
            return "radseq"
        return "wgs"
    if strat in ("rad-seq", "gbs", "restriction digest", "other") and (
        strat != "other" or any(k in t for k in ("rad", "ddrad", "gbs", "2b-rad", "2brad"))
    ):
        return "radseq"
    if strat == "atac-seq":
        return "atacseq"
    if strat == "chip-seq":
        return "chipseq"
    return None


def _run_bytes(row: dict[str, str]) -> int:
    total = 0
    for token in (row.get("fastq_bytes") or "").split(";"):
        token = token.strip()
        if token.isdigit():
            total += int(token)
    return total


def _suggest_profile(gb: float) -> str:
    if gb >= 300.0:
        return "klone"
    if gb >= 80.0:
        return "raven"
    return "desktop"


def build_backlog_rows(
    runs: list[dict[str, str]],
    *,
    sweep_date: str | None = None,
    per_assay: bool = False,
) -> list[dict[str, str]]:
    """Aggregate ENA read_run rows into backlog.tsv dictionaries."""
    today = sweep_date or date.today().isoformat()
    source = f"ENA sweep {today}"

    by_project: dict[str, dict[str, list[dict[str, str]]]] = defaultdict(lambda: defaultdict(list))
    titles: dict[str, str] = {}
    all_strategies: dict[str, set[str]] = defaultdict(set)

    for r in runs:
        acc = _pick_bioproject(r)
        if not acc:
            continue
        title = (r.get("study_title") or "").strip()
        if title and acc not in titles:
            titles[acc] = title
        strat = (r.get("library_strategy") or "").strip()
        if strat:
            all_strategies[acc].add(strat)
        chem = infer_chemistry(strat, r.get("library_selection", ""), title)
        if chem is None:
            continue
        by_project[acc][chem].append(r)

    rows: list[dict[str, str]] = []
    for acc, chem_map in by_project.items():
        has_rnaseq = "rnaseq" in chem_map
        title = titles.get(acc, "")
        other_strats = sorted(all_strategies[acc])

        if per_assay:
            items = sorted(chem_map.items(), key=lambda kv: (CHEMISTRY_PRIORITY.get(kv[0], 99), kv[0]))
        else:
            primary_chem = min(chem_map, key=lambda c: (CHEMISTRY_PRIORITY.get(c, 99), -len(chem_map[c]), c))
            all_runs = [r for rs in chem_map.values() for r in rs]
            items = [(primary_chem, all_runs)]

        for chem, proj_runs in items:
            unique_runs = {r["run_accession"]: r for r in proj_runs if r.get("run_accession")}
            n_runs = len(unique_runs)
            if n_runs == 0:
                continue
            primary_runs = chem_map[chem] if not per_assay else proj_runs
            n_primary = len({r["run_accession"] for r in primary_runs if r.get("run_accession")})
            total_bytes = sum(_run_bytes(r) for r in unique_runs.values())
            gb = round(total_bytes / 1e9, 1)

            if chem == "rnaseq":
                paired = "self"
            elif has_rnaseq:
                paired = "same project"
            else:
                paired = "check"

            extra_chems = [c for c in sorted(chem_map) if c != chem]
            note_parts = []
            if title:
                note_parts.append(title[:160] + ("..." if len(title) > 160 else ""))
            if extra_chems and not per_assay:
                counts = ", ".join(f"{c}:{len({r['run_accession'] for r in chem_map[c]})}" for c in extra_chems)
                note_parts.append(f"multi-assay ({chem}:{n_primary}, {counts})")
            elif len(other_strats) > 1:
                note_parts.append(f"ENA strategies: {', '.join(other_strats)}")

            rows.append(
                {
                    "accession": acc,
                    "suggested_study_id": "(name on claim)",
                    "chemistry": chem,
                    "runs": str(n_runs),
                    "fastq_gb": f"{gb:.1f}",
                    "paired_rnaseq": paired,
                    "suggested_profile": _suggest_profile(gb),
                    "source": source,
                    "notes": " | ".join(note_parts),
                }
            )

    rows.sort(
        key=lambda r: (
            CHEMISTRY_PRIORITY.get(r["chemistry"], 99),
            -int(r["runs"]),
            r["accession"],
        )
    )
    return rows


def write_backlog(rows: list[dict[str, str]], out_path: Path) -> Path:
    out_path = Path(out_path)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("w", newline="") as fh:
        writer = csv.DictWriter(fh, fieldnames=BACKLOG_COLUMNS, delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    return out_path


def run_sweep(repo: Path, *, out_path: Path | None = None, per_assay: bool = False) -> dict:
    try:
        target_taxid = taxid(repo)
    except (FileNotFoundError, SpeciesError):
        target_taxid = "6565"
    runs = fetch_ena_runs(target_taxid)
    rows = build_backlog_rows(runs, per_assay=per_assay)
    dest = out_path or (repo / "registry" / "backlog.tsv")
    write_backlog(rows, dest)
    counts: dict[str, int] = defaultdict(int)
    for r in rows:
        counts[r["chemistry"]] += 1
    return {
        "taxid": target_taxid,
        "total_runs": len(runs),
        "projects": len(rows),
        "by_chemistry": dict(sorted(counts.items())),
        "out": str(dest),
    }
