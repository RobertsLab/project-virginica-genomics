#!/bin/bash
#SBATCH --job-name=whale-JOHNSON2020-stage
#SBATCH --account=coenv
#SBATCH --partition=compute
#SBATCH --cpus-per-task=2
#SBATCH --mem=8G
#SBATCH --time=2-00:00:00
#SBATCH --output=/gscratch/srlab/%u/whale/logs/%x-%j.out
# Reference bundle, then the Tag-seq and bisulfite FASTQ (34 GB), all
# checksum-verified. Safe to resubmit: finished files are skipped.
set -eo pipefail
source data/studies/JOHNSON2020_DERMO_RRBS/klone/env.sh
require_study_branch

# klone's proxy often answers 503 for ENA's file server, and whale gives up on a
# file after 4 tries in about 35 s. Repeat the command, which keeps what is
# already verified, until it succeeds.
retry() {
    local n=1
    until "$@"; do
        if [ "$n" -ge "${RETRY_MAX:-200}" ]; then echo "gave up after $n rounds: $*" >&2; return 1; fi
        n=$((n + 1))
        echo "round $n in ${RETRY_WAIT:-300} s: $*"
        sleep "${RETRY_WAIT:-300}"
    done
}

retry whale fetch-reference --rnaseq
retry whale fetch-fastq --study "$STUDY" --accession PRJNA604121 \
    --manifest "data/studies/$STUDY/rnaseq/fastq_manifest.tsv" \
    --dest "$WHALE_RAW/$STUDY/rnaseq"
retry whale fetch-fastq --study "$STUDY"

# Not --mark-staged: it commits and pushes in one step, so it cannot be repeated
# if only the push fails.
if grep -q '^stage: registered' "data/studies/$STUDY/status.yaml"; then
    # set-status commits these verification records too.
    git add "data/studies/$STUDY/fastq_staged.tsv" "data/studies/$STUDY/rnaseq/fastq_staged.tsv"
    whale set-status --stage fastq_staged --no-push --note "80 files, 30.1 GB, MD5 verified"
fi
RETRY_MAX=20 RETRY_WAIT=60 retry git push --quiet origin "$BRANCH"
