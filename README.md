# platform-images

Every container image the data platform runs, built here and pushed to **`ghcr.io/<org>/...`** (`<org>` = the
GitHub owner of this repo, lower case; see platform-infra README, *Installation-specific values*).
The cluster pulls **only** from there (an air-gap-style setup): chart images, Jobs, init containers and the k3s system
images. platform-infra (same owner) pins the tags; its CI rejects any other registry.

---

## 1. Layout

| Folder | Pushed as | What |
|---|---|---|
| `mirror/<name>/` | `ghcr.io/<org>/<name>:<version>-<shortsha>` | An upstream image, unchanged: `FROM <upstream>:${VERSION}`. |
| `k3s/<name>/` | `ghcr.io/<org>/rancher/<name>:<version>` | A k3s system image (CoreDNS, pause, ...). **Exact upstream tag**: k3s hard-codes the names (platform-infra `make cluster` sets `--system-default-registry=ghcr.io/<org>`). |
| `airflow/` | `ghcr.io/<org>/airflow:<version>-<shortsha>` | Airflow 3 + Cosmos + providers; dbt-core + dbt-starrocks in `/opt/dbt-venv`. No separate dbt image: Cosmos runs dbt inside Airflow task pods. |
| `starrocks/` | `ghcr.io/<org>/starrocks:...` | StarRocks FE + Postgres JDBC driver (`/opt/starrocks/drivers/postgresql.jar`). |
| `starrocks-cn/` | `ghcr.io/<org>/starrocks-cn:...` | StarRocks CN + the same driver (JDBC catalog scans run on the CN). |
| `ranger-admin/` | `ghcr.io/<org>/ranger-admin:...` | Apache Ranger admin + StarRocks service definition; `install.properties` = stock + env-rendered overrides (no default passwords). |
| `scripts/` | | CI helpers: `changed-images.sh`, `trivy-gate.sh`, `bump-infra.sh`. |
| `infra-tags.yaml` | | Where platform-infra pins each image's tag when a chart splits repository/tag. |
| `versions.env` | | Base versions of the custom images (for reference). |

Every image folder has a `Dockerfile` with `ARG VERSION=<version>`. That line is what CI reads to name the tag.

---

## 2. How a change flows

1. Open a PR that changes a folder (bump `ARG VERSION=`, change a pin, edit a Dockerfile).
2. CI (`.github/workflows/build.yml`) builds **only the changed folders**: hadolint → `docker buildx build` → Trivy gate.
3. Merge. On `main`, CI builds again, **pushes** `<version>-<shortsha>` (shortsha = the merge commit on `main`, 7 chars),
   and **signs** it with cosign (keyless, GitHub OIDC).
4. CI opens **one PR in platform-infra** (`chore(images): bump from platform-images <sha>`). It rewrites every full
   reference `ghcr.io/<org>/<name>:<tag>` under `values/` and `manifests/`, updates the split repository/tag pins
   listed in `infra-tags.yaml`, and records the tag in `images.lock.yaml`. **Merging that PR deploys** (ArgoCD).
   Close it instead to keep the current tag.

Find a pushed tag:

- the platform-infra PR description, or the build run's summary table (Actions → build);
- `gh api /user/packages/container/<name>/versions -q '.[0:3][] | .metadata.container.tags[]'` (newest first);
- after CI finished on `main`: `echo "$(sed -n 's/^ARG VERSION=//p' <dir>/Dockerfile)-$(git rev-parse --short=7 HEAD)"`.

Rebuild without a change: Actions → **build** → Run workflow (`images` = `all` or folders, e.g. `mirror/traefik airflow`).

---

## 3. Recipes

### Upgrade a mirrored image
Edit `ARG VERSION=` in `mirror/<name>/Dockerfile`, PR, merge, merge the platform-infra PR.
If a chart upgrade brings a new default image, mirror it first, then point the values at it.

### Mirror a new upstream image
```bash
mkdir mirror/<name>
cat > mirror/<name>/Dockerfile <<'EOF'
# Mirror of <registry>/<repo> (no changes). Bump VERSION, merge, CI pushes and opens the infra tag PR.
ARG VERSION=<tag>
FROM <registry>/<repo>:${VERSION}
LABEL org.opencontainers.image.source="https://github.com/<org>/platform-images"
EOF
```
Use the fully qualified upstream name (`docker.io/library/...`, `quay.io/...`). If platform-infra pins it as a split
repository/tag pair, add the tag's location to `infra-tags.yaml`.

### Change a custom image
- **airflow**: Airflow-side packages in `airflow/requirements-airflow.txt` are installed against Airflow's official
  constraints file for `${VERSION}`; keep them on the constraints' versions. dbt pins are in
  `airflow/requirements-dbt.txt` (`mysql-connector-python` must stay `<9.3`: newer makes `server_version` read-only and
  dbt-starrocks crashes on connect).
- **starrocks / starrocks-cn**: keep `VERSION` and the JDBC driver pin identical in both. Downloads use
  `ADD --checksum=sha256:...`; update the checksum with the version (`sha256sum` of the file, cross-check with the
  publisher's `.sha1`).
- **ranger-admin**: the entrypoint (`ranger-entrypoint.sh`) renders `install.properties` = the image's stock file
  (kept as `install.properties.stock`) + the keys in `install.properties.overrides`, with `${VAR}` taken from the
  environment; it refuses to start if any variable is missing. Change only override keys; the stock defaults
  (`JAVA_VERSION_REQUIRED`, `*_core_file`, ...) must stay. `setup.sh` writes its whole environment (passwords)
  into its log, so the entrypoint never prints that log: on failure it shows redacted error lines only, and deletes
  the log and the rendered file after setup.

### Test locally
```bash
docker buildx build --load -t test-img <dir>
docker run --rm test-img /opt/dbt-venv/bin/dbt --version     # airflow: absolute paths run directly
hadolint --failure-threshold error <dir>/Dockerfile
./scripts/trivy-gate.sh <dir> test-img custom                # needs trivy
```

---

## 4. Security checks

- **Trivy gate** (`scripts/trivy-gate.sh`): mirrors and k3s images are report-only (upstream, unchanged).
  **Custom images fail on HIGH/CRITICAL findings that their base image doesn't already have**, i.e. anything our
  layers add. Inherited findings are reported but need an upstream release (StarRocks, Ranger and Airflow base images
  ship many). Reviewed exceptions go in `.trivyignore` (one CVE id per line, with a comment why).
- **Checksums**: every downloaded file is pinned with `ADD --checksum`. A mismatch stops the build. Re-run once if it
  looks like a transient download problem; if it repeats, investigate before changing the checksum.
- **Signatures**: verify an image was built by this repo's `main`:
  ```bash
  cosign verify ghcr.io/<org>/<name>:<tag> \
    --certificate-identity-regexp '^https://github.com/<org>/platform-images/\.github/workflows/build\.yml@refs/heads/main$' \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com
  ```

### Use this repo for another installation
Replace `<org>` everywhere it is written (`git grep -n 'ghcr.io/'` and `git grep -n 'github.com/'`: Dockerfile
`LABEL`s, `scripts/bump-infra.sh`, `.github/workflows/build.yml` (`OWNER`, the platform-infra repository)), set the
repository settings below, and run **build** with `images` = `all` once so every package exists before platform-infra's `make cluster`.

---

## 5. Repository settings this depends on

| Setting | Purpose |
|---|---|
| Secret **`INFRA_PR_TOKEN`** | Fine-grained personal access token, repository **platform-infra only**, permissions *Contents: read/write* and *Pull requests: read/write*. Used by the `infra-pr` job. If missing or expired, builds still push and the job skips with a warning. Renew: create a new token, `gh secret set INFRA_PR_TOKEN -R <org>/platform-images`. |
| Branch protection on `main` | Required check `pr-checks` (aggregates every build in the run). |
| Package visibility | New packages start **public** (pushed from this public repo). Some are private; both work, because the cluster pulls with node-level credentials (platform-infra `make registry`). GitHub has no API to change visibility: Package settings → Change visibility. |

---

## 6. Housekeeping

`.github/workflows/cleanup.yml` (Sundays 03:17 UTC, or Run workflow): per package, keeps the newest **20** build tags
(`...-<7 hex>`) and deletes older ones. Never deleted: release tags (`v1.2.3`), k3s exact tags, cosign signatures,
untagged versions. Pinning a tag older than the newest 20 in platform-infra will stop working after cleanup.

---

## 7. Troubleshooting

| Symptom | Fix |
|---|---|
| `build` didn't run for my change | Only folders with a `Dockerfile` containing `ARG VERSION=` are built, and only when files inside them changed. |
| No platform-infra PR after a merge | Check the `infra-pr` job: token missing/expired, or a mapping in `infra-tags.yaml` points at a file that doesn't exist. |
| `digest mismatch` in a build | A pinned download changed or was served wrong. Re-run once; if it persists, verify the file against the publisher before updating the checksum. |
| `trivy-gate: FAIL, ... introduced by <dir>` | Our layer added a vulnerable package: upgrade it, or add a reviewed exception to `.trivyignore`. |
| Image runs locally but not in the cluster | Check the tag is in platform-infra and the package exists: `gh api /user/packages/container/<name>/versions`. |

Conventions: small commits, one concern each, conventional messages; rebase-merge.
