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

# ids <image> <outfile>: write "CVE|pkg|version" lines; abort the gate if the scan itself fails
# (an empty base scan would otherwise make every finding look "new").
ids() {
  local json; json="$(mktemp -p . .trivy-XXXXXX.json)"   # relative: works for a containerised trivy too
  trivy image "${opts[@]}" --format json --output "$json" "$1" || { echo "trivy-gate: scan of $1 failed"; exit 1; }
  jq -e ".SchemaVersion" "$json" >/dev/null || { echo "trivy-gate: no scan results for $1"; exit 1; }
  jq -r '[.Results[]? | .Vulnerabilities[]? | "\(.VulnerabilityID)|\(.PkgName)|\(.InstalledVersion)"] | unique | .[]' "$json" | sort > "$2"
  rm -f "$json"
}

echo "== Trivy report for $ref"
trivy image "${opts[@]}" --format table "$ref" | grep -E '^Total:|^[^ ].*\(' || true
[[ "$kind" == custom ]] || { echo "trivy-gate: $kind image, report only"; exit 0; }

base="$(sed -n 's/^FROM[[:space:]]\+\([^[:space:]]\+\).*/\1/p' "$dir/Dockerfile" | head -1)"
# substitute every ARG default that the FROM line uses (VERSION, PYTHON_VERSION, ...)
while IFS='=' read -r name value; do
  base="${base//\$\{$name\}/$value}"
done < <(sed -n 's/^ARG \([A-Za-z_][A-Za-z0-9_]*\)=\(.*\)$/\1=\2/p' "$dir/Dockerfile")
[[ "$base" != *'${'* ]] || { echo "trivy-gate: cannot resolve base image '$base'"; exit 1; }
echo "== base image: $base"
b="$(mktemp)"; r="$(mktemp)"
ids "$base" "$b"; ids "$ref" "$r"
echo "== findings: base $(wc -l < "$b"), image $(wc -l < "$r")"
new="$(comm -13 "$b" "$r")"; rm -f "$b" "$r"
if [[ -n "$new" ]]; then
  echo "trivy-gate: FAIL, HIGH/CRITICAL findings introduced by $dir (not in $base):"
  sed 's/|/  /g; s/^/  /' <<<"$new"
  echo "Fix them, or add a reviewed exception (CVE id + reason) to .trivyignore."
  exit 1
fi
echo "trivy-gate: OK, no HIGH/CRITICAL findings added on top of $base"
