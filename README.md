# platform-images

Container images for the dev data platform, pushed to `ghcr.io/pepper178/<image>`.

| Folder | Image |
|---|---|
| `airflow/` | Airflow 3 + Cosmos + providers, dbt in `/opt/dbt-venv` |
| `dbt-starrocks/` | dbt-core + dbt-starrocks |
| `ranger-admin/` | Apache Ranger admin + StarRocks service definition |
| `starrocks/` | StarRocks FE + Postgres JDBC driver |

Base image versions live in `versions.env`.
