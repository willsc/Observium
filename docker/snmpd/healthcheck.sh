#!/usr/bin/env bash
# Container healthcheck: prove the agent answers a full SNMPv3 authPriv
# request locally. Credentials are read from the environment (not passed on a
# shell command line by the orchestrator). Queries sysUpTime.0 by numeric OID
# so no MIB files are required.
set -euo pipefail

: "${SNMP_V3_USER:=observium}"
: "${SNMP_V3_AUTH_PROTO:=SHA-256}"
: "${SNMP_V3_PRIV_PROTO:=AES}"
: "${SNMP_V3_AUTH_PASS:?}"
: "${SNMP_V3_PRIV_PASS:?}"

exec snmpget -v3 -l authPriv \
    -u "$SNMP_V3_USER" \
    -a "$SNMP_V3_AUTH_PROTO" -A "$SNMP_V3_AUTH_PASS" \
    -x "$SNMP_V3_PRIV_PROTO" -X "$SNMP_V3_PRIV_PASS" \
    -Oqv -t 2 -r 1 \
    127.0.0.1:161 .1.3.6.1.2.1.1.3.0 >/dev/null
