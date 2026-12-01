// BWA-MEM2 indexing (cached per assembly) and alignment + duplicate marking.
process BWA_MEM2_INDEX {
    tag "${assembly}"
    label 'process_high'
    container 'quay.io/biocontainers/bwa-mem2:2.2.1--hd03093a_5'
    storeDir { "${params.bwa_index_dir ?: params.reference_dir}/${assembly}/bwa_mem2_index" }

    input:
    tuple val(assembly), path(genome_fasta)

    output:
    tuple val(assembly), path("bwa_index"), emit: index
    path "versions.yml", emit: versions

    script:
    """
    mkdir -p bwa_index
    bwa-mem2 index -p bwa_index/genome ${genome_fasta}
    cp ${genome_fasta} bwa_index/genome.fa
    printf 'BWA_MEM2_INDEX:\\n  bwa-mem2: "%s"\\n' "\$(bwa-mem2 version 2>&1 | tail -n1)" > versions.yml
    """

    stub:
    """
    mkdir -p bwa_index
    touch bwa_index/genome.0123 bwa_index/genome.amb bwa_index/genome.ann bwa_index/genome.bwt.2bit.64 bwa_index/genome.pac bwa_index/genome.fa
    printf 'BWA_MEM2_INDEX:\\n  bwa-mem2: "stub"\\n' > versions.yml
    """
}

process BWA_MEM2_ALIGN {
    tag "${assembly}:${sample_id}"
    label 'process_high'
    container 'quay.io/biocontainers/mulled-v2-e5d375990341c5aef3c9aff74f96f66f65375ef6:2d15960ccea84e249a150b7f5d4db3a42fc2d6c3-0'
    publishDir path: { "${params.outdir}/${params.study_id}/${assembly}/wgs/bam" }, mode: params.publish_mode, pattern: "*.markdup.bam*", enabled: params.publish_bams
    publishDir path: { "${params.outdir}/${params.study_id}/${assembly}/wgs/qc" }, mode: params.publish_mode, pattern: "*.{flagstat,coverage.tsv}"

    input:
    tuple val(assembly), val(sample_id), path(reads), path(index_dir)

    output:
    tuple val(assembly), val(sample_id), path("${sample_id}.markdup.bam"), path("${sample_id}.markdup.bam.bai"), emit: bam
    tuple val(assembly), val(sample_id), path("${sample_id}.flagstat"), path("${sample_id}.coverage.tsv"), emit: stats
    path "versions.yml", emit: versions

    script:
    def fq = reads instanceof Collection ? reads as List : [reads]
    def rg = "@RG\\tID:${sample_id}\\tSM:${sample_id}\\tPL:ILLUMINA"
    def dedup_flag = params.chemistry == 'radseq' ? '' : '-r'
    """
    bwa-mem2 mem -t ${task.cpus} -R '${rg}' ${index_dir}/genome ${fq.join(' ')} \\
        | samtools fixmate -m -@ 2 - - \\
        | samtools sort -@ 4 -m 2G - \\
        | samtools markdup ${dedup_flag} -@ 2 - ${sample_id}.markdup.bam
    samtools index -@ 2 ${sample_id}.markdup.bam
    samtools flagstat -@ 2 ${sample_id}.markdup.bam > ${sample_id}.flagstat
    samtools coverage ${sample_id}.markdup.bam > ${sample_id}.coverage.tsv
    printf 'BWA_MEM2_ALIGN:\\n  bwa-mem2: "%s"\\n  samtools: "%s"\\n' \\
        "\$(bwa-mem2 version 2>&1 | tail -n1)" "\$(samtools --version | head -n1 | sed 's/samtools //')" > versions.yml
    """

    stub:
    """
    touch ${sample_id}.markdup.bam ${sample_id}.markdup.bam.bai
    printf '100 + 0 in total (QC-passed reads + QC-failed reads)\\n85 + 0 mapped (85.00%% : N/A)\\n' > ${sample_id}.flagstat
    printf '#rname\\tstartpos\\tendpos\\tnumreads\\tcovbases\\tcoverage\\tmeandepth\\tmeanbaseq\\tmeanmapq\\nchr1\\t1\\t1000\\t100\\t800\\t80.0\\t10.0\\t35.0\\t50.0\\n' > ${sample_id}.coverage.tsv
    printf 'BWA_MEM2_ALIGN:\\n  bwa-mem2: "stub"\\n  samtools: "stub"\\n' > versions.yml
    """
}
