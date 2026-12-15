#!/bin/bash
#SBATCH --job-name=whale-JOHNSON2020-stage
#SBATCH --account=coenv
#SBATCH --partition=compute
#SBATCH --cpus-per-task=2
#SBATCH --mem=8G
#SBATCH --time=1-00:00:00
#SBATCH --output=/gscratch/srlab/%u/whale/logs/%x-%j.out
# Reference bundle, then the Tag-seq and bisulfite FASTQ (34 GB), all
# checksum-verified. Safe to resubmit: finished files are skipped.
set -eo pipefail
source data/studies/JOHNSON2020_DERMO_RRBS/klone/env.sh
require_study_branch

whale fetch-reference --rnaseq
whale fetch-fastq --study "$STUDY" --accession PRJNA604121 \
    --manifest "data/studies/$STUDY/rnaseq/fastq_manifest.tsv" \
    --dest "$WHALE_RAW/$STUDY/rnaseq"
# Last, because it also moves the study to fastq_staged (commits and pushes).
whale fetch-fastq --mark-staged
