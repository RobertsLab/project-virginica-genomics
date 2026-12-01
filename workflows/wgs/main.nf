#!/usr/bin/env nextflow
/*
 * Virginica Genomics :: WGS & population genomics workflow — FASTQ in,
 * duplicate-marked BAMs, joint VCFs, and alignment QC out, run per assembly.
 *
 *   FASTQC
 *   FASTP -> BWA_MEM2_ALIGN (per assembly) -> BCFTOOLS_CALL -> WGS_QC -> MULTIQC -> MANIFEST
 *
 * Inputs come from the reference bundle (`whale fetch-reference` creates
 * genomic.fna per assembly) and the study's sample sheet (sample_id,
 * run_accession, fastq_1, fastq_2).
 *
 *   nextflow run workflows/wgs -c config/<STUDY_ID>.config -profile raven
 *   nextflow run workflows/wgs -profile test -stub
 */

nextflow.enable.dsl = 2

include { FASTQC }                        from '../../modules/wgs/fastqc.nf'
include { FASTP }                         from '../../modules/wgs/fastp.nf'
include { BWA_MEM2_INDEX; BWA_MEM2_ALIGN } from '../../modules/wgs/bwa_mem2.nf'
include { BCFTOOLS_CALL }                 from '../../modules/wgs/variants.nf'
include { WGS_QC }                        from '../../modules/wgs/qc.nf'
include { MULTIQC }                       from '../../modules/wgs/multiqc.nf'
include { MANIFEST }                      from '../../modules/wgs/manifest.nf'
include { runAssemblies }                 from '../../modules/common/species.nf'

def rawDir() {
    return params.wgs_raw_dir ?: "${params.raw_dir}/${params.study_id}"
}

def resolveFastq(String p) {
    if (!p) return null
    def f = p.startsWith('/') ? file(p) : file("${rawDir()}/${p}")
    if (!f.exists()) error "FASTQ not found: ${f}"
    return f
}

def assemblyFasta(String assembly) {
    return file("${params.reference_dir}/${assembly}/genomic.fna", checkIfExists: true)
}

def gitCommit() {
    try {
        def proc = ['git', '-C', projectDir.toString(), 'rev-parse', 'HEAD'].execute()
        proc.waitFor()
        return proc.exitValue() == 0 ? proc.text.trim() : null
    } catch (Exception ignored) {
        return null
    }
}

workflow {
    main:
    if (!params.study_id) error "params.study_id is not set (study config)"
    def defaultSheet = file("data/studies/${params.study_id}/wgs/samplesheet.tsv")
    def fallbackSheet = file("data/studies/${params.study_id}/samplesheet.tsv")
    def samplesheet = file(params.wgs_samplesheet ?: (defaultSheet.exists() ? defaultSheet : fallbackSheet))
    if (!samplesheet.exists()) {
        error "No WGS sample sheet at ${samplesheet}; build it with whale fetch-samplesheet --assay wgs."
    }

    def rows = samplesheet.splitCsv(header: true, sep: '\t')
    def ids = rows*.sample_id
    def dupes = ids.findAll { id -> ids.count(id) > 1 }.unique()
    if (dupes) error "sample_id repeated in ${samplesheet}: ${dupes}"

    def assemblies = runAssemblies()
    assemblies_ch = Channel.fromList(assemblies).map { asm -> tuple(asm, assemblyFasta(asm)) }

    reads_ch = Channel
        .fromList(rows)
        .map { row ->
            def reads = [resolveFastq(row.fastq_1), resolveFastq(row.fastq_2)].findAll { it != null }
            if (!reads) error "no FASTQ for sample ${row.sample_id}"
            tuple(row.sample_id, reads)
        }

    FASTQC(reads_ch)
    FASTP(reads_ch)
    BWA_MEM2_INDEX(assemblies_ch)

    align_in = BWA_MEM2_INDEX.out.index
        .combine(FASTP.out.reads)
        .map { asm, idx, sid, reads -> tuple(asm, sid, reads, idx) }

    BWA_MEM2_ALIGN(align_in)

    bams_grouped = BWA_MEM2_ALIGN.out.bam
        .groupTuple(by: 0)
        .join(assemblies_ch)
        .map { asm, sids, bams, bais, fasta -> tuple(asm, fasta, bams.flatten(), bais.flatten()) }

    BCFTOOLS_CALL(bams_grouped)

    stats_grouped = BWA_MEM2_ALIGN.out.stats
        .map { asm, sid, flagstat, cov -> tuple(asm, [flagstat, cov]) }
        .groupTuple(by: 0)
        .map { asm, stat_lists -> tuple(asm, stat_lists.flatten(), samplesheet) }

    WGS_QC(stats_grouped)

    qc_inputs = FASTQC.out.zip.map { sid, f -> f }.flatten()
        .mix(FASTP.out.json.map { sid, f -> f })
        .collect()

    multiqc_in = BWA_MEM2_ALIGN.out.stats
        .map { asm, sid, flagstat, cov -> tuple(asm, [flagstat, cov]) }
        .groupTuple(by: 0)
        .join(BCFTOOLS_CALL.out.stats)
        .combine(qc_inputs.toList().map { [it] })
        .map { asm, stat_lists, vcf_stats, shared_qc ->
            tuple(asm, (stat_lists.flatten() + [vcf_stats] + shared_qc.flatten()))
        }

    MULTIQC(multiqc_in)

    shared_versions = FASTQC.out.versions
        .mix(FASTP.out.versions, BWA_MEM2_INDEX.out.versions, BWA_MEM2_ALIGN.out.versions,
             BCFTOOLS_CALL.out.versions, WGS_QC.out.versions, MULTIQC.out.versions)
        .collect()

    manifest_in = WGS_QC.out.qc
        .join(BCFTOOLS_CALL.out.stats)
        .map { asm, qc_tsv, vcf_stats -> tuple(asm, qc_tsv, vcf_stats, samplesheet) }

    def run_params = groovy.json.JsonOutput.toJson([
        study_id: params.study_id, workflow: 'wgs', assemblies: assemblies,
        wgs_aligner: params.wgs_aligner, wgs_min_mapq: params.wgs_min_mapq,
        wgs_min_baseq: params.wgs_min_baseq, wgs_min_depth: params.wgs_min_depth,
        profile: workflow.profile, nextflow_version: nextflow.version.toString(),
        run_name: workflow.runName, commit: workflow.commitId ?: gitCommit(),
        session: workflow.sessionId.toString(),
    ])
    MANIFEST(manifest_in, shared_versions, run_params)
}
