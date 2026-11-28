#!/usr/bin/env bash
# trivy-gate.sh <image-dir> <built-image-ref> <kind>
#   mirror/k3s: report HIGH/CRITICAL, never fail (upstream image, unchanged).
#   custom:     fail if the image has fixable HIGH/CRITICAL findings that its base image does NOT have
#               (i.e. introduced by our layers), minus reviewed exceptions in .trivyignore.
#               Findings inherited from the base image are reported only (they need an upstream release).
set -euo pipefail
dir="$1"; ref="$2"; kind="$3"
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# One DB download, then both scans use the same DB (otherwise a CVE published in between looks "new").
trivy image --quiet --download-db-only
trivy image --quiet --download-java-db-only
opts=(--quiet --no-progress --skip-db-update --skip-java-db-update --severity HIGH,CRITICAL --ignore-unfixed --ignorefile .trivyignore)

ids() { trivy image "${opts[@]}" --format json "$1" | jq -r '[.Results[]? | .Target as $t | .Vulnerabilities[]? | "\(.VulnerabilityID)|\(.PkgName)|\(.InstalledVersion)"] | unique | .[]'; }

echo "== Trivy report for $ref"
trivy image "${opts[@]}" --format table "$ref" | grep -E '^Total:|^[^ ].*\(' || true
[[ "$kind" == custom ]] || { echo "trivy-gate: $kind image, report only"; exit 0; }

version="$(sed -n 's/^ARG VERSION=//p' "$dir/Dockerfile" | head -1)"
base="$(sed -n 's/^FROM[[:space:]]\+\([^[:space:]]\+\).*/\1/p' "$dir/Dockerfile" | head -1)"
base="${base//\$\{VERSION\}/$version}"
echo "== base image: $base"
new="$(comm -13 <(ids "$base" | sort) <(ids "$ref" | sort))"
if [[ -n "$new" ]]; then
  echo "trivy-gate: FAIL, HIGH/CRITICAL findings introduced by $dir (not in $base):"
  sed 's/|/  /g; s/^/  /' <<<"$new"
  echo "Fix them, or add a reviewed exception (CVE id + reason) to .trivyignore."
  exit 1
fi
echo "trivy-gate: OK, no HIGH/CRITICAL findings added on top of $base"
