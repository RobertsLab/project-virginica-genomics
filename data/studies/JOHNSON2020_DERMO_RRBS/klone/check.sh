#!/bin/bash
# Quick checks before submitting anything. Downloads nothing, changes nothing
# outside the folders env.sh creates. Run from the checkout's root:
#   bash data/studies/JOHNSON2020_DERMO_RRBS/klone/check.sh
HERE=data/studies/JOHNSON2020_DERMO_RRBS/klone
source "$HERE/env.sh" || exit 1
fail=0
ok()   { echo "ok    $1"; }
bad()  { echo "FAIL  $1"; fail=1; }
warn() { echo "warn  $1"; }

if [ "$(git branch --show-current)" = "$BRANCH" ]; then ok "on $BRANCH"; else bad "not on $BRANCH"; fi
for t in whale nextflow java git; do
    if command -v "$t" >/dev/null; then ok "$t: $(command -v "$t")"; else bad "$t not found (is $WHALE_ENV set up?)"; fi
done
if git config user.name >/dev/null && git config user.email >/dev/null; then ok "git identity"; else bad "set git user.name and user.email"; fi
if git push --dry-run origin "HEAD:$BRANCH" >/dev/null 2>&1; then ok "can push to GitHub"; else bad "cannot push to GitHub (signed in? branch up to date?)"; fi
if whale validate-study "registry/studies/$STUDY.yaml" --strict >/dev/null; then ok "study YAML"; else bad "study YAML"; fi
if nextflow -c "config/$STUDY.config" -c "$HERE/klone.config" config workflows/methylation -profile klone >/dev/null; then
    ok "Nextflow config"; else bad "Nextflow config"; fi
host=$(sed -n 's/^upload_target: *\([^:]*\):.*/\1/p' data/data_host.yaml)
if ssh -o BatchMode=yes -o ConnectTimeout=15 "$host" true 2>/dev/null; then ok "SSH key for $host"; else
    warn "no SSH login to $host: the run will stop at qc_passed and the methylomes stay on scrubbed"; fi
for d in /gscratch/scrubbed /gscratch/srlab; do hyakstorage "$d" 2>/dev/null || warn "could not read hyakstorage $d"; done
if [ "$fail" = 0 ]; then echo "Ready."; else echo "Fix the FAIL lines first."; fi
exit "$fail"
