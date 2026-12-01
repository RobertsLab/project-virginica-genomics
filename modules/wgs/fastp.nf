// Adapter and quality trimming with fastp for WGS / RAD-seq reads.
process FASTP {
    tag "${sample_id}"
    label 'process_medium'
    container 'quay.io/biocontainers/fastp:0.23.4--h5f740d0_0'
    publishDir "${params.outdir}/${params.study_id}/wgs/qc", mode: params.publish_mode, pattern: "*.fastp.{json,html}"

    input:
    tuple val(sample_id), path(reads)

    output:
    tuple val(sample_id), path("${sample_id}_trimmed_R*.fastq.gz"), emit: reads
    tuple val(sample_id), path("${sample_id}.fastp.json"), emit: json
    path "${sample_id}.fastp.html", emit: html
    path "versions.yml", emit: versions

    script:
    def fq = reads instanceof Collection ? reads as List : [reads]
    def io = fq.size() == 1 \
        ? "-i ${fq[0]} -o ${sample_id}_trimmed_R1.fastq.gz" \
        : "-i ${fq[0]} -I ${fq[1]} -o ${sample_id}_trimmed_R1.fastq.gz -O ${sample_id}_trimmed_R2.fastq.gz --detect_adapter_for_pe"
    """
    fastp ${io} ${params.wgs_fastp_args ?: ''} \\
        --thread ${task.cpus} \\
        --json ${sample_id}.fastp.json \\
        --html ${sample_id}.fastp.html \\
        --report_title "${sample_id} fastp report"
    printf 'FASTP:\\n  fastp: "%s"\\n' "\$(fastp --version 2>&1 | sed -e 's/fastp //g')" > versions.yml
    """

    stub:
    def n = reads instanceof Collection ? (reads as List).size() : 1
    """
    touch ${sample_id}_trimmed_R1.fastq.gz ${n == 2 ? "${sample_id}_trimmed_R2.fastq.gz" : ''} ${sample_id}.fastp.html
    printf '{"summary": {"before_filtering": {"total_reads": 0}, "after_filtering": {"total_reads": 0}}}\\n' > ${sample_id}.fastp.json
    printf 'FASTP:\\n  fastp: "stub"\\n' > versions.yml
    """
}
