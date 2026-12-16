# Running JOHNSON2020_DERMO_RRBS on klone

Follows [docs/compute_profiles.md](../../../../docs/compute_profiles.md). Only
the lead assembly (`GCF_002022765.2`) is run here: the methylation and RNA-seq
workflows do not put the assembly in their output path, so a second-assembly run
into the same folders would overwrite this one.

| File | What |
|---|---|
| `env.sh` | paths and environment, sourced by the rest |
| `check.sh` | checks tools, sign-ins, config and storage before you submit |
| `01_stage.sbatch` | reference bundle and all 34 GB of FASTQ |
| `02_methylation.sbatch` | head job for the 40 bisulfite libraries |
| `03_tagseq.sbatch` | head job for the 40 Tag-seq libraries |
| `klone.config` | sends the three deepest libraries' alignments to a 24 h partition |

## 1. Set up, once

On a login node, clone the repository and check out the study branch:

```bash
mkdir -p /gscratch/srlab/$USER/whale/logs /gscratch/srlab/$USER/github
cd /gscratch/srlab/$USER/github
git clone https://github.com/RobertsLab/project-virginica-genomics.git
cd project-virginica-genomics
git worktree add ../virginica-JOHNSON2020_DERMO_RRBS study/PRJNA604121/JOHNSON2020_DERMO_RRBS
```

The `logs` folder must exist before the first `sbatch`, or Slurm cannot write
the job's output.

Build the environment in an interactive job, not on the login node:

```bash
salloc --account=srlab --partition=ckpt-all --cpus-per-task=4 --mem=16G --time=2:00:00
```

```bash
source /gscratch/srlab/$USER/miniforge3/etc/profile.d/conda.sh   # your Miniforge
conda create -y -p /gscratch/srlab/$USER/whale/env -c conda-forge -c bioconda python=3.12 'nextflow>=24.10' openjdk=17 git gh
conda activate /gscratch/srlab/$USER/whale/env
pip install -e /gscratch/srlab/$USER/github/project-virginica-genomics
exit
```

If Miniforge is somewhere else, change `MINIFORGE` at the top of `env.sh`.

Back on the login node, with that environment active, set up the sign-ins. The
runs commit and push their own results, so git needs a name, an email and a
GitHub sign-in:

```bash
git config --global user.name "<your name>"
git config --global user.email "<your email>"
gh auth login --hostname github.com --git-protocol https
```

Uploading the methylomes also needs an SSH key that gannet accepts without a
password. Without one the run still finishes, but the study stops at
`qc_passed`.

## 2. Check, then submit

Everything from here runs from the root of the study checkout:

```bash
cd /gscratch/srlab/$USER/github/virginica-JOHNSON2020_DERMO_RRBS
git pull --ff-only
bash data/studies/JOHNSON2020_DERMO_RRBS/klone/check.sh
```

Once it says `Ready.`, look at `hyakalloc` for room on `coenv compute`, and
submit the jobs. Each waits for the one before it to succeed:

```bash
K=data/studies/JOHNSON2020_DERMO_RRBS/klone
stage=$(sbatch --parsable $K/01_stage.sbatch)
rrbs=$(sbatch --parsable --dependency=afterok:$stage $K/02_methylation.sbatch)
sbatch --dependency=afterok:$rrbs $K/03_tagseq.sbatch
```

If `coenv compute` is full, give the next partition on the command line, which
overrides the script: `sbatch --account=srlab --partition=cpu-g2-mem2x ...`.
Change `klone.config` to match.

While jobs are queued or running, do not push to this branch from another
machine: the jobs' own pushes would then be rejected.

## 3. Watch

```bash
squeue -u $USER
tail -f /gscratch/srlab/$USER/whale/logs/whale-JOHNSON2020-rrbs-*.out
```

Expect `Tunnel connection failed: 503` lines while staging: klone's proxy drops
some connections to ENA. The job waits 5 minutes and repeats until every file is
verified.

After a failure, fix the cause and submit the same script again. Downloads skip
what is already verified, and the workflows resume their own last run. A later
job that was waiting on the failed one never starts: `scancel` it and submit it
again too.

## 4. After the methylation run

Look at `qc_summary.tsv` before using the results:

- **Coverage gate.** `qc_min_cpgs_5x` is 1,000,000, which may be too strict for
  epiGBS. Seven libraries also have under 2 million read pairs. If good
  libraries fail only on this, set a lower value in
  `config/JOHNSON2020_DERMO_RRBS.config`, say why in the study YAML's
  `curation_notes`, commit, and submit `02` again.
- **Mapping** will look high, since the deposited reads appear to be ones that
  had already mapped.
- **M-bias** at the read ends shows whether the AseI/NsiI cut sites need
  clipping (`trim_args`).

If the upload to gannet failed, repeat it once the key works:

```bash
source data/studies/JOHNSON2020_DERMO_RRBS/klone/env.sh
whale record-run --results $WHALE_METHYLOMES/JOHNSON2020_DERMO_RRBS
```

Outputs, reads and the reference are on `/gscratch/scrubbed`, which deletes
files untouched for 21 days. When both runs are recorded and uploaded, clear the
work directory, `/gscratch/srlab/$USER/whale/work/JOHNSON2020_DERMO_RRBS`.
