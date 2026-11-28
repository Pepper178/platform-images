# syntax=docker/dockerfile:1.7
# StarRocks FE + Postgres JDBC driver (for the raw_olist JDBC catalog, task 09).
# The CN image (starrocks-cn/) ships the same driver: JDBC scans run on the CN. Ranger plugin config files are mounted into fe/conf (task 12).
ARG VERSION=4.1.8
FROM starrocks/fe-ubuntu:${VERSION}

ARG PG_JDBC_VERSION=42.7.15
ARG PG_JDBC_SHA256=9776fca62dfc84f312d5c1aff9791f6f3cf56d518a8eca4a3a8dca7a95ef8881
ADD --checksum=sha256:${PG_JDBC_SHA256} \
    https://repo1.maven.org/maven2/org/postgresql/postgresql/${PG_JDBC_VERSION}/postgresql-${PG_JDBC_VERSION}.jar \
    /opt/starrocks/drivers/postgresql-${PG_JDBC_VERSION}.jar
# Stable name for catalog driver_url (file:///opt/starrocks/drivers/postgresql.jar).
RUN ln -s postgresql-${PG_JDBC_VERSION}.jar /opt/starrocks/drivers/postgresql.jar \
 && chmod 0644 /opt/starrocks/drivers/postgresql-${PG_JDBC_VERSION}.jar

LABEL org.opencontainers.image.source="https://github.com/Pepper178/platform-images" \
      org.opencontainers.image.description="StarRocks FE with the PostgreSQL JDBC driver"
