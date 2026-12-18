#!/bin/bash
#SBATCH --job-name=whale-JOHNSON2020-rrbs
#SBATCH --account=coenv
#SBATCH --partition=compute
#SBATCH --cpus-per-task=2
#SBATCH --mem=8G
#SBATCH --time=4-00:00:00
#SBATCH --output=/gscratch/srlab/%u/whale/logs/%x-%j.out
# Nextflow head job for the 40 bisulfite libraries. Its tasks are separate
# Slurm jobs. Resubmit after a failure: it resumes its own last run.
set -eo pipefail
source data/studies/JOHNSON2020_DERMO_RRBS/klone/env.sh
require_study_branch

# shellcheck disable=SC2046  # two words or none
nextflow -log "$LAB/logs/nextflow-rrbs-$SLURM_JOB_ID.log" \
    run workflows/methylation \
    -c "config/$STUDY.config" \
    -c "data/studies/$STUDY/klone/klone.config" \
    -profile klone \
    -name "rrbs_$SLURM_JOB_ID" $(resume_args rrbs)
