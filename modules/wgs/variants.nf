// Joint variant calling per study & assembly with bcftools mpileup + call.
process BCFTOOLS_CALL {
    tag "${assembly}:${params.study_id}"
    label 'process_high'
    container 'quay.io/biocontainers/bcftools:1.21--h8b25389_0'
    publishDir path: { "${params.outdir}/${params.study_id}/${assembly}/wgs/variants" }, mode: params.publish_mode, pattern: "*.vcf.gz*"
    publishDir path: { "${params.outdir}/${params.study_id}/${assembly}/wgs/qc" }, mode: params.publish_mode, pattern: "*.bcftools.stats"

    input:
    tuple val(assembly), path(genome_fasta), path(bams), path(bais)

    output:
    tuple val(assembly), path("${params.study_id}.${assembly}.vcf.gz"), path("${params.study_id}.${assembly}.vcf.gz.tbi"), emit: vcf
    tuple val(assembly), path("${params.study_id}.${assembly}.bcftools.stats"), emit: stats
    path "versions.yml", emit: versions

    script:
    """
    ls -1 *.markdup.bam > bam.list
    bcftools mpileup -f ${genome_fasta} -b bam.list -q ${params.wgs_min_mapq} -Q ${params.wgs_min_baseq} -a DP,AD -Ou \\
        | bcftools call -mv -Oz -o ${params.study_id}.${assembly}.vcf.gz --threads ${task.cpus}
    bcftools index -t ${params.study_id}.${assembly}.vcf.gz
    bcftools stats ${params.study_id}.${assembly}.vcf.gz > ${params.study_id}.${assembly}.bcftools.stats
    printf 'BCFTOOLS_CALL:\\n  bcftools: "%s"\\n' "\$(bcftools --version | head -n1 | sed 's/bcftools //')" > versions.yml
    """

    stub:
    """
    touch ${params.study_id}.${assembly}.vcf.gz ${params.study_id}.${assembly}.vcf.gz.tbi
    printf 'SN\\t0\\tnumber of SNPs:\\t0\\nSN\\t0\\tnumber of indels:\\t0\\n' > ${params.study_id}.${assembly}.bcftools.stats
    printf 'BCFTOOLS_CALL:\\n  bcftools: "stub"\\n' > versions.yml
    """
}
