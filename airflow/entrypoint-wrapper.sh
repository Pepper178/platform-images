#!/usr/bin/env bash
# Run an absolute-path executable directly (e.g. /opt/dbt-venv/bin/dbt --version); everything else goes to
# Airflow's own /entrypoint unchanged (which turns unknown arguments into `airflow <args>`).
if [[ "${1:-}" == /* && -x "${1}" && ! -d "${1}" ]]; then
  exec "$@"
fi
exec /entrypoint "$@"
