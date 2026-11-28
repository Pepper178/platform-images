# platform-images

Every image the dev platform runs, pushed to GHCR packages `ghcr.io/pepper178/...`.
The cluster pulls only from there: k3s node-level credentials (`make registry`, `/etc/rancher/k3s/registries.yaml`)
and `--system-default-registry` for k3s system images. Packages may be public or private; the node credentials
pull both. New packages start public (pushed from this public repo); make one private in its Package settings
if it ever contains something non-public. GitHub has no API for changing package visibility.

| Folder | Pushed as | What |
|---|---|---|
| `mirror/<name>/` | `ghcr.io/pepper178/<name>:<version>-<shortsha>` | upstream image, unchanged (`FROM upstream:${VERSION}`) |
| `k3s/<name>/` | `ghcr.io/pepper178/rancher/<name>:<version>` | k3s system image (exact upstream tag; k3s hard-codes it) |
| `airflow/` | `ghcr.io/pepper178/airflow:<version>-<shortsha>` | Airflow 3 + Cosmos + providers; dbt-core + dbt-starrocks in `/opt/dbt-venv` (run by Cosmos, no separate dbt image) |
| `ranger-admin/` | `ghcr.io/pepper178/ranger-admin:...` | Apache Ranger admin + StarRocks service definition |
| `starrocks/` | `ghcr.io/pepper178/starrocks:...` | StarRocks FE + Postgres JDBC driver |
| `starrocks-cn/` | `ghcr.io/pepper178/starrocks-cn:...` | StarRocks CN + the same JDBC driver (JDBC scans run on the CN) |

## Changing an image

1. Edit `ARG VERSION=` (or the build) in the folder's `Dockerfile`, open a PR.
2. CI (`.github/workflows/build.yml`) lints, builds and scans only the changed folders.
   Custom images fail on HIGH/CRITICAL CVEs (reviewed exceptions in `.trivyignore`); mirrors are report-only.
3. On merge, CI pushes and signs (cosign keyless) the new tag.
4. CI opens **one PR in `platform-infra`** for the merge (`scripts/bump-infra.sh`): it rewrites every full
   reference `ghcr.io/pepper178/<name>:<tag>` and the split repository/tag pins listed in `infra-tags.yaml`,
   and records the tag in `images.lock.yaml`. Merge it and ArgoCD rolls the change out.
   Needs repository secret `INFRA_PR_TOKEN` (fine-grained PAT, repo `platform-infra` only:
   Contents read/write, Pull requests read/write).

Weekly (`.github/workflows/cleanup.yml`): keeps the newest 20 `<version>-<shortsha>` tags per package; never
deletes release tags, k3s exact tags or signatures.

Rebuild by hand: Actions -> build -> Run workflow (`images=all` or a list of folders).
