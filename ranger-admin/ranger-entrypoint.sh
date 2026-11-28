#!/bin/bash
# Ranger admin entrypoint: render install.properties from env, run setup (idempotent), start admin.
# Replaces the stock ranger.sh, which shares one password across all accounts and creates sample services.
set -euo pipefail
: "${RANGER_DB_HOST:?}" "${RANGER_DB_PASSWORD:?}" "${RANGER_ADMIN_PASSWORD:?}" "${RANGER_TAGSYNC_PASSWORD:?}" \
  "${RANGER_USERSYNC_PASSWORD:?}" "${RANGER_KEYADMIN_PASSWORD:?}" "${RANGER_EXTERNAL_URL:?}"
export RANGER_DB_NAME="${RANGER_DB_NAME:-ranger}" RANGER_DB_USER="${RANGER_DB_USER:-ranger}"

props="${RANGER_HOME}/admin/install.properties"
umask 077
python3 - "$RANGER_SCRIPTS/install.properties.tmpl" "$props" <<'PY'
import os, re, sys
src, dst = sys.argv[1], sys.argv[2]
text = open(src).read()
missing = set()
def sub(m):
    v = os.environ.get(m.group(1))
    if v is None:
        missing.add(m.group(1)); return ""
    return v
out = re.sub(r"\$\{([A-Z_][A-Z0-9_]*)\}", sub, text)
if missing:
    sys.exit("ranger-entrypoint: missing env: " + ", ".join(sorted(missing)))
open(dst, "w").write(out)
PY

cd "${RANGER_HOME}/admin"
echo "ranger-entrypoint: running setup.sh (safe to re-run; applies schema/patches only when needed)"
./setup.sh > /var/log/ranger/setup.log 2>&1 || { tail -50 /var/log/ranger/setup.log; exit 1; }
rm -f "$props"

# Serve under a sub-path (e.g. /ranger behind Traefik) instead of "/": ranger.contextName.
if [ -n "${RANGER_CONTEXT_PATH:-}" ]; then
  python3 - "${RANGER_HOME}/admin/ews/webapp/WEB-INF/classes/conf/ranger-admin-default-site.xml" "$RANGER_CONTEXT_PATH" <<'PY'
import sys, xml.etree.ElementTree as ET
path, ctx = sys.argv[1], sys.argv[2]
tree = ET.parse(path)
for prop in tree.getroot().findall("property"):
    if prop.findtext("name") == "ranger.contextName":
        prop.find("value").text = ctx
        break
else:
    p = ET.SubElement(tree.getroot(), "property"); ET.SubElement(p, "name").text = "ranger.contextName"; ET.SubElement(p, "value").text = ctx
tree.write(path)
print("ranger-entrypoint: ranger.contextName =", ctx)
PY
fi
echo "ranger-entrypoint: starting Ranger admin"
./ews/ranger-admin-services.sh start
pid=""
for i in $(seq 1 60); do
  pid="$(pgrep -f org.apache.ranger.server.tomcat.EmbeddedServer || true)"; [ -n "$pid" ] && break; sleep 2
done
[ -n "$pid" ] || { echo "ranger-entrypoint: Ranger admin did not start"; exit 1; }
# stream the admin logs to stdout (audit goes to the log too)
exec tail --pid="$pid" -F /var/log/ranger/ranger-admin-*.log 2>/dev/null
