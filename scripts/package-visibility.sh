#!/usr/bin/env bash
# scripts/package-visibility.sh [<owner>]: visibility of the GHCR package of every image folder in this repo.
# Uses the per-package API (the package list endpoints leave private packages out). Needs `gh` logged in as the
# owner (or an org member) with the read:packages scope. <owner> defaults to the owner of this repo's origin.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
owner="${1:-$(gh repo view --json owner -q .owner.login)}"
kind="$(gh api "/users/$owner" -q .type)"            # User or Organization
base="/users/$owner"; [[ "$kind" == Organization ]] && base="/orgs/$owner"

for dockerfile in */Dockerfile */*/Dockerfile; do
  d="$(dirname "$dockerfile")"
  grep -q '^ARG VERSION=' "$dockerfile" || continue      # same rule as scripts/changed-images.sh
  case "$d" in
    mirror/*) name="${d#mirror/}" ;;
    k3s/*)    name="rancher/${d#k3s/}" ;;
    *)        name="$d" ;;
  esac
  vis="$(gh api "$base/packages/container/${name//\//%2F}" -q .visibility 2>/dev/null)" || vis="not pushed yet"
  printf '%-36s %s\n' "$name" "$vis"
done | sort -b -k2,2 -k1,1
