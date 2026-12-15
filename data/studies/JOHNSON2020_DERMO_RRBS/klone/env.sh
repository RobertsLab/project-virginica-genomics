# Environment for JOHNSON2020_DERMO_RRBS on klone. Sourced by every script here.
# Paths follow docs/compute_profiles.md: work, temp and logs on the lab fileset;
# reads, reference and outputs on scrubbed (deleted after 21 days untouched).

# Edit if your Miniforge is elsewhere (or export MINIFORGE before submitting).
MINIFORGE=${MINIFORGE:-/gscratch/srlab/$USER/miniforge3}

LAB=/gscratch/srlab/$USER/whale
SCRUBBED=/gscratch/scrubbed/$USER/whale
STUDY=JOHNSON2020_DERMO_RRBS
BRANCH=study/PRJNA604121/$STUDY
WHALE_ENV=$LAB/env

export NXF_HOME=$SCRUBBED/nxf-home
export NXF_TEMP=$LAB/tmp
export WHALE_WORKDIR=$LAB/work/$STUDY
export WHALE_RAW=$SCRUBBED/raw
export WHALE_REFERENCE=$SCRUBBED/reference
export WHALE_METHYLOMES=$SCRUBBED/methylomes
export GIT_TERMINAL_PROMPT=0

# Slurm would pass TMPDIR on to every task and into the containers.
unset TMPDIR

mkdir -p "$LAB/logs" "$NXF_HOME" "$NXF_TEMP" "$WHALE_WORKDIR" \
    "$WHALE_RAW" "$WHALE_REFERENCE" "$WHALE_METHYLOMES"

if [ -d "$WHALE_ENV" ]; then
    source "$MINIFORGE/etc/profile.d/conda.sh"
    conda activate "$WHALE_ENV"
fi

# Runs record themselves by committing here, so the branch has to be right.
require_study_branch() {
    local have
    have=$(git branch --show-current)
    if [ "$have" != "$BRANCH" ]; then
        echo "Run this from the root of the $BRANCH checkout (here: '$have')." >&2
        exit 1
    fi
}

# Both workflows launch from this folder, so a bare -resume could pick up the
# other one's run. Resume the last run whose name starts with "<prefix>_".
resume_args() {
    local last=""
    if [ -f .nextflow/history ]; then
        last=$(awk -F'\t' -v p="^$1_" '$3 ~ p {n=$3} END {print n}' .nextflow/history)
    fi
    if [ -n "$last" ]; then echo "-resume $last"; fi
}
