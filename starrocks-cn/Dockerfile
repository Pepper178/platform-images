# syntax=docker/dockerfile:1.7
# StarRocks CN + Postgres JDBC driver. JDBC catalog scans (raw_olist, task 09) run on the CN, which loads
# the driver from the catalog's driver_url (file:///opt/starrocks/drivers/postgresql.jar) - same path as the FE image.
ARG VERSION=4.1.8
FROM starrocks/cn-ubuntu:${VERSION}

ARG PG_JDBC_VERSION=42.7.15
ARG PG_JDBC_SHA256=9776fca62dfc84f312d5c1aff9791f6f3cf56d518a8eca4a3a8dca7a95ef8881
ADD --checksum=sha256:${PG_JDBC_SHA256} \
    https://repo1.maven.org/maven2/org/postgresql/postgresql/${PG_JDBC_VERSION}/postgresql-${PG_JDBC_VERSION}.jar \
    /opt/starrocks/drivers/postgresql-${PG_JDBC_VERSION}.jar
RUN ln -s postgresql-${PG_JDBC_VERSION}.jar /opt/starrocks/drivers/postgresql.jar \
 && chmod 0644 /opt/starrocks/drivers/postgresql-${PG_JDBC_VERSION}.jar

LABEL org.opencontainers.image.source="https://github.com/Pepper178/platform-images" \
      org.opencontainers.image.description="StarRocks CN with the PostgreSQL JDBC driver"
