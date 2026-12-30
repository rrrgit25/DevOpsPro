#!/usr/bin/env bash
# Pin an environment to an immutable image digest and push the change to main (GitOps).
# Usage: pin-image.sh <env> <digest> <tag> <commit-message>
set -euo pipefail
env="$1" digest="$2" tag="$3" msg="$4"
f="deploy/environments/${env}/values.yaml"

[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "::error::bad digest '$digest'"; exit 1; }
git config user.name  "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
sed -i -E "s|^  digest: .*|  digest: \"${digest}\"|; s|^  tag: .*|  tag: \"${tag}\"|" "$f"
git commit -am "$msg" || { echo "nothing to commit"; exit 0; }
# Retry on races with other pushes to main.
for i in 1 2 3 4 5; do
  git push origin HEAD:main && exit 0
  echo "push rejected, rebasing (attempt $i)"
  git pull --rebase origin main
done
exit 1
