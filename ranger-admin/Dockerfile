# syntax=docker/dockerfile:1.7
# Apache Ranger admin + StarRocks service definition. install.properties is rendered from env at start
# (no default passwords in the image); Postgres (platform-pg) via the image's /usr/share/java/postgresql.jar.
ARG VERSION=2.9.0
FROM apache/ranger:${VERSION}

# StarRocks service definition (registered by ranger-init in task 12), pinned to the StarRocks release in use.
USER root
RUN install -d -o ranger -g ranger -m 0755 /opt/ranger/servicedefs
# ldap3: the usersync script (platform-infra .charts/ranger) reads people and groups from LDAP with it.
RUN python3 -m pip install --no-cache-dir ldap3==2.9.1 pyasn1==0.6.5 && python3 -c "import ldap3"
USER ranger
ARG STARROCKS_REF=4.1.8
ARG STARROCKS_SERVICEDEF_SHA256=fcf850623685259d4490ecd5b70413a654a37b7082644e04f0ee6bc3164310b8
ADD --checksum=sha256:${STARROCKS_SERVICEDEF_SHA256} --chown=ranger:ranger --chmod=0644 \
    https://raw.githubusercontent.com/StarRocks/starrocks/${STARROCKS_REF}/conf/ranger/ranger-servicedef-starrocks.json \
    /opt/ranger/servicedefs/ranger-servicedef-starrocks.json

# Keep the stock install.properties (all defaults); the entrypoint renders install.properties = stock + overrides.
RUN cp /opt/ranger/admin/install.properties /opt/ranger/admin/install.properties.stock
COPY --chown=ranger:ranger install.properties.overrides /home/ranger/scripts/install.properties.overrides
COPY --chown=ranger:ranger --chmod=0755 ranger-entrypoint.sh /home/ranger/scripts/ranger-entrypoint.sh

ENTRYPOINT ["/home/ranger/scripts/ranger-entrypoint.sh"]
LABEL org.opencontainers.image.source="https://github.com/Pepper178/platform-images" \
      org.opencontainers.image.description="Apache Ranger admin + StarRocks service definition, env-rendered install.properties"
