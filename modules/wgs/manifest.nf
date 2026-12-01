// Run manifest per assembly for WGS / RAD-seq workflows.
process MANIFEST {
    tag "${assembly}"
    label 'process_low'
    container 'quay.io/biocontainers/python:3.12.12'
    publishDir path: { "${params.outdir}/${params.study_id}/${assembly}/wgs" }, mode: 'copy'

    input:
    tuple val(assembly), path(qc_summary), path(vcf_stats), path(samplesheet)
    path versions, stageAs: "versions*.yml"
    val run_params

    output:
    tuple val(assembly), path("run_manifest.json"), emit: manifest

    script:
    """
    cat <<'EOF_PARAMS' > params.json
    ${run_params}
    EOF_PARAMS
    python3 - <<'EOF_PY'
    import hashlib, json, pathlib
    def sha256(p):
        h = hashlib.sha256()
        with open(p, 'rb') as fh:
            for chunk in iter(lambda: fh.read(1 << 20), b''):
                h.update(chunk)
        return h.hexdigest()
    versions = {}
    for f in sorted(pathlib.Path('.').glob('versions*.yml')):
        proc = None
        for line in f.read_text().splitlines():
            if line and not line.startswith(' '):
                proc = line.rstrip(':')
            elif proc and ':' in line:
                k, v = line.strip().split(':', 1)
                versions.setdefault(proc, {})[k] = v.strip().strip('"')
    manifest = {
        'assembly': '${assembly}',
        'params': json.loads(pathlib.Path('params.json').read_text()),
        'tool_versions': versions,
        'inputs': {
            'samplesheet': {'name': '${samplesheet.name}', 'sha256': sha256('${samplesheet}')},
        },
        'outputs': {
            'qc_summary': sha256('${qc_summary}'),
            'bcftools_stats': sha256('${vcf_stats}'),
        },
    }
    pathlib.Path('run_manifest.json').write_text(json.dumps(manifest, indent=2) + '\\n')
    EOF_PY
    """

    stub:
    """
    printf '{"assembly": "${assembly}", "stub": true}\\n' > run_manifest.json
    """
}
