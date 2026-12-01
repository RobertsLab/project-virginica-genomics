"""Unit tests for ENA sweep grouping and backlog generation (src/whale/sweep.py)."""
from __future__ import annotations

import csv

from whale.sweep import BACKLOG_COLUMNS, build_backlog_rows, infer_chemistry, write_backlog


def test_infer_chemistry_across_assays():
    assert infer_chemistry("Bisulfite-Seq", "RANDOM", "Oyster WGBS") == "wgbs"
    assert infer_chemistry("Bisulfite-Seq", "Reduced Representation", "RRBS study") == "rrbs"
    assert infer_chemistry("Bisulfite-Seq", "RANDOM", "Enzymatic methyl-seq (EM-seq)") == "emseq"
    assert infer_chemistry("MBD-Seq", "RANDOM", "MBD-BSseq") == "mbd"
    assert infer_chemistry("MeDIP-Seq", "RANDOM", "MeDIP") == "medip"
    assert infer_chemistry("RNA-Seq", "cDNA", "Transcriptome") == "rnaseq"
    assert infer_chemistry("WGS", "RANDOM", "Whole genome resequencing") == "wgs"
    assert infer_chemistry("WGS", "RANDOM", "Low-coverage WGS population genomics") == "lcwgs"
    assert infer_chemistry("WGS", "RANDOM", "Pool-seq of Atlantic oysters") == "poolseq"
    assert infer_chemistry("RAD-Seq", "Restriction Digest", "ddRAD") == "radseq"
    assert infer_chemistry("OTHER", "Restriction Digest", "MethylRAD-seq of oyster") == "radseq"
    assert infer_chemistry("ATAC-Seq", "RANDOM", "ATAC") == "atacseq"
    assert infer_chemistry("AMPLICON", "PCR", "16S amplicon") is None


def test_build_backlog_rows_collapses_multi_assay_and_marks_paired_rnaseq():
    runs = [
        {
            "study_accession": "SRP1",
            "secondary_study_accession": "PRJNA100",
            "study_title": "Oyster OA methylation and expression",
            "run_accession": "SRR1",
            "library_strategy": "Bisulfite-Seq",
            "library_selection": "RANDOM",
            "fastq_bytes": "50000000000;50000000000",
        },
        {
            "study_accession": "SRP1",
            "secondary_study_accession": "PRJNA100",
            "study_title": "Oyster OA methylation and expression",
            "run_accession": "SRR2",
            "library_strategy": "RNA-Seq",
            "library_selection": "cDNA",
            "fastq_bytes": "10000000000;10000000000",
        },
        {
            "study_accession": "SRP2",
            "secondary_study_accession": "PRJNA200",
            "study_title": "Popgen WGS",
            "run_accession": "SRR3",
            "library_strategy": "WGS",
            "library_selection": "RANDOM",
            "fastq_bytes": "350000000000",
        },
    ]
    rows = build_backlog_rows(runs, sweep_date="2026-12-01")
    assert [r["accession"] for r in rows] == ["PRJNA100", "PRJNA200"]
    p100, p200 = rows
    assert p100["chemistry"] == "wgbs"
    assert p100["runs"] == "2"
    assert p100["fastq_gb"] == "120.0"
    assert p100["paired_rnaseq"] == "same project"
    assert p100["suggested_profile"] == "raven"
    assert "multi-assay (wgbs:1, rnaseq:1)" in p100["notes"]

    assert p200["chemistry"] == "wgs"
    assert p200["paired_rnaseq"] == "check"
    assert p200["suggested_profile"] == "klone"

    per_assay = build_backlog_rows(runs, sweep_date="2026-12-01", per_assay=True)
    assert [(r["accession"], r["chemistry"]) for r in per_assay] == [
        ("PRJNA100", "wgbs"),
        ("PRJNA200", "wgs"),
        ("PRJNA100", "rnaseq"),
    ]


def test_write_backlog_roundtrip(tmp_path):
    rows = build_backlog_rows(
        [
            {
                "study_accession": "SRP9",
                "secondary_study_accession": "PRJNA999",
                "study_title": "Standalone RNA-seq",
                "run_accession": "SRR9",
                "library_strategy": "RNA-Seq",
                "library_selection": "cDNA",
                "fastq_bytes": "5000000000",
            }
        ],
        sweep_date="2026-12-01",
    )
    out = write_backlog(rows, tmp_path / "backlog.tsv")
    with out.open() as fh:
        reader = csv.DictReader(fh, delimiter="\t")
        assert reader.fieldnames == BACKLOG_COLUMNS
        loaded = list(reader)
    assert len(loaded) == 1
    assert loaded[0]["paired_rnaseq"] == "self"
    assert loaded[0]["suggested_profile"] == "desktop"
