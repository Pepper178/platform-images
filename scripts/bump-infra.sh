#!/usr/bin/env bash
# bump-infra.sh <platform-infra checkout> <name> <tag>   (name as pushed under ghcr.io/pepper178/, e.g. starrocks-cn)
#  1. every full reference ghcr.io/pepper178/<name>:<anything> under values/ and manifests/ -> :<tag>
#  2. every split repository/tag pin listed for <name> in infra-tags.yaml -> <tag>
#  3. images.lock.yaml: latest pushed tag per image (also for images not deployed yet)
# Requires yq v4.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
infra="$1"; name="$2"; tag="$3"
ref="ghcr.io/pepper178/${name}"
[[ "$tag" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "bump-infra: bad tag '$tag'" >&2; exit 1; }
cd "$infra"

# 1. full references (the ':' makes the name exact: starrocks != starrocks-cn)
esc="$(printf '%s' "$ref" | sed 's/[.[\*^$/]/\\&/g')"
grep -rlE "${esc}:[A-Za-z0-9._-]+" values manifests 2>/dev/null | while read -r f; do
  sed -i -E "s#${esc}:[A-Za-z0-9._-]+#${ref}:${tag}#g" "$f"; echo "bump-infra: $f (full ref)"
done || true

# 2. split repository/tag pins
n="$(yq -r ".\"$name\" | length" "$here/infra-tags.yaml")"
for i in $(seq 0 $((n - 1))); do
  f="$(yq -r ".\"$name\"[$i].file" "$here/infra-tags.yaml")"; p="$(yq -r ".\"$name\"[$i].path" "$here/infra-tags.yaml")"
  [[ -f "$f" ]] || { echo "bump-infra: $f missing (mapping for $name)" >&2; exit 1; }
  TAG="$tag" yq -i "${p} = strenv(TAG)" "$f"; echo "bump-infra: $f ${p}"
done

# 3. record
[[ -f images.lock.yaml ]] || printf '# Latest image pushed by platform-images CI, per package (ghcr.io/pepper178/<name>).\n# Written by the platform-images build workflow; ArgoCD does not read this file.\nimages: {}\n' > images.lock.yaml
NAME="$name" REF="${ref}:${tag}" yq -i '.images[strenv(NAME)] = strenv(REF) | .images |= sort_keys(.)' images.lock.yaml
