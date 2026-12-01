// MultiQC report per assembly for WGS / RAD-seq runs.
process MULTIQC {
    tag "${assembly}"
    label 'process_low'
    container 'quay.io/biocontainers/multiqc:1.33--pyhdfd78af_0'
    publishDir path: { "${params.outdir}/${params.study_id}/${assembly}/wgs" }, mode: params.publish_mode, pattern: "*.html"

    input:
    tuple val(assembly), path(inputs, stageAs: "inputs/*/*")

    output:
    tuple val(assembly), path("multiqc_report.html"), emit: report
    path "versions.yml", emit: versions

    script:
    """
    multiqc --force --no-data-dir --filename multiqc_report.html --title "${params.study_id} (${assembly}) WGS" inputs
    printf 'MULTIQC:\\n  multiqc: "%s"\\n' "\$(multiqc --version | sed 's/.*version //')" > versions.yml
    """

    stub:
    """
    touch multiqc_report.html
    printf 'MULTIQC:\\n  multiqc: "stub"\\n' > versions.yml
    """
}
