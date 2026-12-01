# Virginica Genomics — Architecture & Research Plan

**Harmonized public genomics of the eastern oyster (*Crassostrea virginica*, NCBI taxid `6565`), reprocessed from raw reads on standardized reference assemblies.**

Built on the distributed claim-by-branch, schema-validated, Nextflow-orchestrated architecture of [project-white-whale](https://github.com/RobertsLab/project-white-whale), generalized across epigenomics, transcriptomics, and population genomics.

---

## 1. Scientific Goals

1. **Goal 1 — DNA methylation landscape**: Characterize baseline and stress-responsive DNA methylation across tissues, life stages, populations, and environmental stressors (ocean acidification, *Perkinsus marinus*, crude oil, salinity, temperature) using harmonized gene-body and promoter CpG calls and C/T SNP masking.
2. **Goal 2 — Transcriptomics & methylation–expression integration**: Quantify paired and standalone RNA-seq studies with one decoy-aware Salmon index to determine how promoter and gene-body methylation relate to expression level, plasticity, and transcriptional noise.
3. **Goal 3 — Genetic variation & population genomics**: Align public WGS, low-coverage WGS, Pool-seq, and RAD-seq datasets to characterize population structure, genetic diversity, structural/selection signatures, and species-wide C/T SNPs that confound bisulfite methylation calling.

---

## 2. Dual-Assembly Strategy

Every dataset is processed against the reference assemblies listed in [`config/species.yaml`](config/species.yaml) and registered in [`data/reference/genome_assemblies.yaml`](data/reference/genome_assemblies.yaml):

| Role | Assembly ID | RefSeq Accession | GenBank Accession | Annotation Release |
|---|---|---|---|---|
| **Lead (`default: true`)** | `C_virginica-3.0` | `GCF_002022765.2` | `GCA_002022765.4` | Crassostrea virginica Annotation Release 100 |
| **Check (`check: true`)** | `ASM5347728v1` | `GCF_053477285.1` | `GCA_053477285.1` | GCF_053477285.1-RS_2025_12 |

- **Lead assembly (`GCF_002022765.2`)**: Drives the dashboard, pooled gene-level atlas, differential methylation (`whale differential`), and paper replication (`whale replicate`).
- **Second-assembly check (`GCF_053477285.1`)**: Verifies whether cross-study patterns, variant calls, and gene-level findings hold on the newer 2025 assembly.
- **No lift-over, no mixing**: Results are stored per assembly (`<outdir>/<STUDY_ID>/<ASSEMBLY>/`) and never lifted over or combined across assemblies.

---

## 3. Assay Tiers & Workflows

| Assay Family | Controlled Terms (`assay_chemistry.yaml`) | Workflow | Key Outputs |
|---|---|---|---|
| Base-resolution methylation | `wgbs`, `emseq`, `pbat`, `rrbs`, `bs_capture` | `workflows/methylation` | Bismark deduplicated BAMs, CpG reports, gene-body/promoter matrices, QC gate |
| Enrichment methylation | `medip`, `mbd` | `workflows/enrichment` | Bowtie2 alignments, CpG-normalized bin counts, QC summary |
| Transcriptomics | `rnaseq` | `workflows/rnaseq` | Decoy-aware Salmon quant, gene/transcript TPM & count matrices, MultiQC |
| WGS & population genomics | `wgs`, `lcwgs`, `poolseq`, `radseq` | `workflows/wgs` | `bwa-mem2` markdup BAMs, `bcftools` joint VCFs, coverage/mapping QC, MultiQC |
| Bisulfite C/T SNP mask | (pooled WGBS BAMs) | `workflows/snp_mask` | BISCUIT pileup, `snps.tsv.gz`, `cpg_mask.bed.gz` |
| Differential methylation | base-resolution studies | `workflows/differential/dss.R` | Harmonized DSS beta-binomial models per gene (`whale differential`) |

---

## 4. Live Backlog & Study Lifecycle

1. **Discovery (`whale sweep-ena`)**: Queries the ENA Portal API for `tax_eq(6565)`, groups runs by BioProject, infers assay chemistry, detects multi-assay projects (`same project` paired RNA-seq), and writes [`registry/backlog.tsv`](registry/backlog.tsv).
2. **Claiming (`whale start-study`)**: Creates a dedicated `study/<ACCESSION>-<STUDY_ID>` branch and `../virginica-<STUDY_ID>` worktree, stubbing `registry/studies/<STUDY_ID>.yaml`, `data/studies/<STUDY_ID>/status.yaml`, and `config/<STUDY_ID>.config`.
3. **Metadata & Staging (`whale fetch-samplesheet`, `whale fetch-fastq`)**: Pulls deposited ENA run/BioSample attributes with `--assay methylation|rnaseq|wgs|all`, validates against `schemas/study.schema.json` and `registry/controlled_vocabularies/`, and verifies FASTQ MD5 checksums.
4. **Execution & Recording**: Runs Nextflow on `desktop`, `raven`, or `klone` (`config/base.config`), records committed summaries (`data/studies/<STUDY_ID>/`), and uploads large binary outputs (methylomes, BAMs, VCFs) to `gannet` (`data/data_host.yaml`).
5. **Publishing (`whale build-dashboard`, `whale build-atlas`)**: Rebuilds [`site/index.html`](site/index.html) and [`site/atlas/`](site/atlas/landscape.html) directly from committed outputs.
