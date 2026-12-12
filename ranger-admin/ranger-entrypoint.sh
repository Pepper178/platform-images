#!/bin/bash
# Ranger admin entrypoint: render install.properties from env, run setup (idempotent), start admin.
# Replaces the stock ranger.sh, which shares one password across all accounts and creates sample services.
set -euo pipefail
: "${RANGER_DB_HOST:?}" "${RANGER_DB_PASSWORD:?}" "${RANGER_ADMIN_PASSWORD:?}" "${RANGER_TAGSYNC_PASSWORD:?}" \
  "${RANGER_USERSYNC_PASSWORD:?}" "${RANGER_KEYADMIN_PASSWORD:?}" "${RANGER_EXTERNAL_URL:?}"
export RANGER_DB_NAME="${RANGER_DB_NAME:-ranger}" RANGER_DB_USER="${RANGER_DB_USER:-ranger}"
# LDAP login (optional): RANGER_AUTH_METHOD=LDAP needs the RANGER_LDAP_* variables; default: local accounts only
export RANGER_AUTH_METHOD="${RANGER_AUTH_METHOD:-NONE}"
for v in URL USER_DN_PATTERN GROUP_SEARCH_BASE GROUP_SEARCH_FILTER BASE_DN BIND_DN BIND_PASSWORD USER_SEARCH_FILTER; do
  v="RANGER_LDAP_$v"
  if [ "$RANGER_AUTH_METHOD" = LDAP ] && [ -z "${!v:-}" ]; then echo "ranger-entrypoint: $v is required for LDAP"; exit 1; fi
  export "$v=${!v:-}"
done

props="${RANGER_HOME}/admin/install.properties"
umask 077
python3 - "$props.stock" "$RANGER_SCRIPTS/install.properties.overrides" "$props" <<'PY2'
import os, re, sys
stock, overrides, dst = sys.argv[1:4]
missing = set()
def sub(m):
    v = os.environ.get(m.group(1))
    if v is None:
        missing.add(m.group(1)); return ""
    return v
want = {}
for line in open(overrides):
    line = line.rstrip("\n")
    if not line.strip() or line.lstrip().startswith("#"):
        continue
    k, _, v = line.partition("=")
    want[k.strip()] = re.sub(r"\$\{([A-Z_][A-Z0-9_]*)\}", sub, v)
if missing:
    sys.exit("ranger-entrypoint: missing env: " + ", ".join(sorted(missing)))
out, seen = [], set()
for line in open(stock):
    k = line.split("=", 1)[0].strip()
    if "=" in line and not line.lstrip().startswith("#") and k in want:
        out.append(f"{k}={want[k]}\n"); seen.add(k)
    else:
        out.append(line)
out += [f"{k}={v}\n" for k, v in want.items() if k not in seen]
open(dst, "w").write("".join(out))
PY2

cd "${RANGER_HOME}/admin"
echo "ranger-entrypoint: running setup.sh (safe to re-run; applies schema/patches only when needed)"
log=/var/log/ranger/setup.log
rc=0; ./setup.sh > "$log" 2>&1 || rc=$?
rm -f "$props"
# setup.sh dumps its environment (passwords) into its log: never print the log, only redacted error lines.
redact() { grep -vE '^declare -x|password|PASSWORD' | grep -E '\[E\]|ERROR|Exception|FAILED' | tail -30 || true; }
if [ "$rc" -ne 0 ] || grep -qE 'failed!|Exiting|must be greater' "$log"; then  # setup.sh can exit 0 on errors
  echo "ranger-entrypoint: setup.sh failed (rc=$rc):"; redact < "$log"; rm -f "$log"; exit 1
fi
rm -f "$log" "${RANGER_HOME}/admin/logfile"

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
