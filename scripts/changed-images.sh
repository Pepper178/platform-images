#!/usr/bin/env bash
# Print a JSON array of image build jobs for the CI matrix.
#   changed-images.sh all                 -> every image dir
#   changed-images.sh <base> <head>       -> image dirs with changes between two commits
# An image dir is any directory with a Dockerfile that declares `ARG VERSION=<version>`:
#   mirror/<name>/ -> ghcr.io/<owner>/<name>:<version>-<shortsha>     (upstream mirror, Trivy report-only)
#   k3s/<name>/    -> ghcr.io/<owner>/rancher/<name>:<version>        (k3s system image, exact upstream tag)
#   <name>/        -> ghcr.io/<owner>/<name>:<version>-<shortsha>     (custom build, Trivy enforced)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

all_dirs() {
  find . -name Dockerfile -not -path './.git/*' -printf '%h\n' | sed 's#^\./##' | sort
}

if [[ "${1:-all}" == "all" ]]; then
  dirs="$(all_dirs)"
else
  base="$1"; head="$2"
  if [[ "$base" =~ ^0+$ ]] || ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    dirs="$(all_dirs)"
  else
    changed="$(git diff --name-only "$base" "$head")"
    dirs="$(all_dirs | while read -r d; do grep -q "^$d/" <<<"$changed" && echo "$d"; done || true)"
  fi
fi

first=1
printf '['
for d in $dirs; do
  version="$(sed -n 's/^ARG VERSION=//p' "$d/Dockerfile" | head -1)"
  [[ -n "$version" ]] || { echo "skip $d: no ARG VERSION" >&2; continue; }
  case "$d" in
    mirror/*) kind=mirror; name="${d#mirror/}" ;;
    k3s/*)    kind=k3s;    name="rancher/${d#k3s/}" ;;
    */*)      echo "skip $d: unknown layout" >&2; continue ;;
    *)        kind=custom; name="$d" ;;
  esac
  [[ $first == 1 ]] || printf ','
  first=0
  printf '{"dir":"%s","name":"%s","version":"%s","kind":"%s"}' "$d" "$name" "$version" "$kind"
done
printf ']\n'
