# Airflow 3 + Cosmos + providers; dbt-core + dbt-starrocks in a separate venv (/opt/dbt-venv) so dbt's
# dependencies never clash with Airflow's. Cosmos runs dbt from there (no separate dbt image).
ARG VERSION=3.2.2
ARG PYTHON_VERSION=3.12
FROM apache/airflow:${VERSION}-python${PYTHON_VERSION}
ARG VERSION
ARG PYTHON_VERSION

COPY requirements-airflow.txt requirements-dbt.txt /tmp/

# Airflow-side packages, constrained to the versions this Airflow release was tested with.
RUN pip install --no-cache-dir \
      "apache-airflow==${VERSION}" \
      -r /tmp/requirements-airflow.txt \
      --constraint "https://raw.githubusercontent.com/apache/airflow/constraints-${VERSION}/constraints-${PYTHON_VERSION}.txt"

# dbt venv (owned by root, read-only for the airflow user).
USER root
RUN python -m venv /opt/dbt-venv \
 && /opt/dbt-venv/bin/pip install --no-cache-dir --upgrade "pip==25.3" \
 && /opt/dbt-venv/bin/pip install --no-cache-dir -r /tmp/requirements-dbt.txt \
 && /opt/dbt-venv/bin/dbt --version \
 && rm -f /tmp/requirements-*.txt
COPY --chmod=0755 entrypoint-wrapper.sh /opt/platform/entrypoint-wrapper.sh
USER airflow
ENTRYPOINT ["/usr/bin/dumb-init", "--", "/opt/platform/entrypoint-wrapper.sh"]

LABEL org.opencontainers.image.source="https://github.com/Pepper178/platform-images" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.description="Airflow ${VERSION} + Cosmos + providers; dbt in /opt/dbt-venv"
