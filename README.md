# Virginica Genomics

**Harmonized public genomics of the eastern oyster (*Crassostrea virginica*, NCBI taxid `6565`), reprocessed from raw reads across DNA methylation, RNA-seq, and WGS/population genomics.**

Built on the architecture of [project-white-whale](https://github.com/RobertsLab/project-white-whale). See [PLAN.md](PLAN.md) for the full design.

## Reference Assemblies

Configured in [`config/species.yaml`](config/species.yaml) and [`data/reference/genome_assemblies.yaml`](data/reference/genome_assemblies.yaml):

- **Lead (`default: true`)**: `C_virginica-3.0` (`GCF_002022765.2`)
- **Second-assembly check (`check: true`)**: `ASM5347728v1` (`GCF_053477285.1`)

## Backlog Snapshot

Populated via live ENA Portal API sweep (`whale sweep-ena`, `tax_eq(6565)`): **4,611 public sequencing runs across 47 BioProjects** in [`registry/backlog.tsv`](registry/backlog.tsv):

- **DNA methylation**: 3 `wgbs` (including multi-assay `PRJNA1089235` and `PRJNA594029` with paired RNA-seq), 2 `rrbs` (including `PRJNA604121` with paired RNA-seq), 1 `mbd` (`PRJNA513384`)
- **WGS & reduced-representation genomics**: 8 `wgs` (including `PRJNA933941`, `PRJNA890664`, `PRJNA1549821`, `PRJNA951786`, `PRJNA376014`), 6 `radseq`
- **Transcriptomics**: 27 standalone `rnaseq` BioProjects (plus 4 paired within multi-assay BioProjects)

## Install

```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -e ".[dev]"
whale --help   # or alias: cvir --help
```

Requires Python >= 3.10. Running Nextflow workflows also requires Nextflow >= 24.10 and Docker, Singularity, or Apptainer.

## Key Commands

| Command | Purpose |
|---|---|
| `whale sweep-ena` | Query ENA for all public `tax_eq(6565)` runs and refresh `registry/backlog.tsv` |
| `whale backlog` | Show every BioProject in the backlog and its claim/registration state |
| `whale start-study --accession <PRJ…> --study-id <ID> --profile <desktop\|raven\|klone>` | Claim a study in its own branch and worktree (`../virginica-<STUDY_ID>`) |
| `whale fetch-samplesheet --bioproject <PRJ…> --assay <methylation\|rnaseq\|wgs\|all>` | Build `samplesheet.tsv`, `fastq_manifest.tsv`, and `ena_provenance.json` from ENA metadata |
| `whale fetch-reference [--assembly <ID>] [--rnaseq]` | Fetch and verify reference FASTA, GTF, feature BEDs, and optional transcriptome |
| `whale fetch-fastq [--mark-staged \| --launch]` | Stage MD5-verified FASTQs and optionally launch Nextflow |
| `whale validate-study` / `validate-status` / `validate-curation` | Validate study YAML, status YAML, and curation TSVs against schemas and vocabularies |
| `whale build-dashboard` | Rebuild `site/data.json` for `site/index.html` |
| `whale build-atlas` | Pool merged, SNP-masked methylation tables into `site/atlas/data/` |
| `whale differential` | Run harmonized per-gene DSS models (`workflows/differential/dss.R`) |
| `whale replicate` | Test published paper claims (`claims.yaml`) against re-derived results |

## Workflows

```bash
nextflow run workflows/methylation -profile test -stub
nextflow run workflows/enrichment  -profile test -stub
nextflow run workflows/rnaseq      -profile test -stub
nextflow run workflows/wgs         -profile test -stub
nextflow run workflows/snp_mask    -profile test -stub
```

## License

MIT. See [LICENSE](LICENSE).
