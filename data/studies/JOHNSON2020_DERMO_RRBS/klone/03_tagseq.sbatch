#!/bin/bash
#SBATCH --job-name=whale-JOHNSON2020-tagseq
#SBATCH --account=coenv
#SBATCH --partition=compute
#SBATCH --cpus-per-task=2
#SBATCH --mem=8G
#SBATCH --time=2-00:00:00
#SBATCH --output=/gscratch/srlab/%u/whale/logs/%x-%j.out
# Nextflow head job for the 40 Tag-seq libraries. Run it after 02, not beside
# it: both commit to and push this branch when they finish.
set -eo pipefail
source data/studies/JOHNSON2020_DERMO_RRBS/klone/env.sh
require_study_branch

# shellcheck disable=SC2046  # two words or none
nextflow -log "$LAB/logs/nextflow-tagseq-$SLURM_JOB_ID.log" \
    run workflows/rnaseq \
    -c "config/$STUDY.config" \
    -profile klone \
    -name "tagseq_$SLURM_JOB_ID" $(resume_args tagseq)
