// Summarize per-sample WGS alignment and coverage metrics and apply QC gate.
process WGS_QC {
    tag "${assembly}"
    label 'process_low'
    container 'quay.io/biocontainers/python:3.12.12'
    publishDir path: { "${params.outdir}/${params.study_id}/${assembly}/wgs" }, mode: params.publish_mode

    input:
    tuple val(assembly), path(stat_files), path(samplesheet)

    output:
    tuple val(assembly), path("qc_summary.tsv"), emit: qc
    path "versions.yml", emit: versions

    script:
    """
    python3 - <<'EOF_PY'
    import csv, pathlib, re

    rows = list(csv.DictReader(open("${samplesheet}"), delimiter="\\t"))
    out_rows = []
    for row in rows:
        sid = row["sample_id"]
        flag_text = pathlib.Path(f"{sid}.flagstat").read_text() if pathlib.Path(f"{sid}.flagstat").exists() else ""
        m = re.search(r"mapped\\s+\\(([0-9.]+)%", flag_text)
        pct_mapped = float(m.group(1)) if m else 0.0
        cov_path = pathlib.Path(f"{sid}.coverage.tsv")
        mean_depth = 0.0
        breadth = 0.0
        if cov_path.exists():
            lines = [ln for ln in cov_path.read_text().splitlines() if ln and not ln.startswith("#")]
            tot_len = 0
            weighted_depth = 0.0
            covered = 0
            for ln in lines:
                cols = ln.split("\\t")
                length = max(0, int(cols[2]) - int(cols[1]) + 1)
                tot_len += length
                covered += int(cols[4])
                weighted_depth += length * float(cols[6])
            if tot_len > 0:
                mean_depth = weighted_depth / tot_len
                breadth = 100.0 * covered / tot_len
        qc_pass = pct_mapped >= ${params.wgs_qc_min_mapping} and mean_depth >= ${params.wgs_qc_min_mean_depth}
        out_rows.append({
            "sample_id": sid,
            "assembly": "${assembly}",
            "condition": row.get("condition", ""),
            "pct_mapped": f"{pct_mapped:.2f}",
            "mean_depth": f"{mean_depth:.2f}",
            "breadth_pct": f"{breadth:.2f}",
            "qc_pass": str(qc_pass).lower(),
        })
    with open("qc_summary.tsv", "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["sample_id", "assembly", "condition", "pct_mapped", "mean_depth", "breadth_pct", "qc_pass"], delimiter="\\t")
        w.writeheader()
        w.writerows(out_rows)
    EOF_PY
    printf 'WGS_QC:\\n  python: "%s"\\n' "\$(python3 --version | sed 's/Python //')" > versions.yml
    """

    stub:
    """
    printf 'sample_id\\tassembly\\tcondition\\tpct_mapped\\tmean_depth\\tbreadth_pct\\tqc_pass\\n' > qc_summary.tsv
    printf 'WGS_QC:\\n  python: "stub"\\n' > versions.yml
    """
}
