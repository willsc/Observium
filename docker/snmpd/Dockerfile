# Observium SNMPv3 agent — standalone, production-ready Net-SNMP target.
# Debian 12 (bookworm) + Net-SNMP. SNMPv3 authPriv only; v1/v2c disabled.
FROM debian:12-slim

LABEL org.opencontainers.image.title="Observium SNMPv3 agent" \
      org.opencontainers.image.description="Hardened Net-SNMP snmpd exposing SNMPv3 authPriv" \
      org.opencontainers.image.source="https://www.observium.org/"

ENV DEBIAN_FRONTEND=noninteractive

# snmpd = the agent; snmp = client tools (used by the container healthcheck).
RUN apt-get update && apt-get install -y --no-install-recommends \
        snmpd snmp \
        ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/* \
    # Drop the distro default config so ONLY our generated, v3-only config is used.
    && rm -f /etc/snmp/snmpd.conf

# Dedicated unprivileged account with a fixed UID/GID for the running daemon.
# /etc/snmp stays root-owned: the (root) entrypoint writes the rendered config
# and snmpd only reads it after dropping privileges.
# /var/lib/snmp is root:snmp_ro with the setgid bit (2775) so BOTH the root
# entrypoint (which seeds the v3 user) and snmpd-as-snmp_ro (which rewrites the
# persisted engineID + localized keys) can write it — no runtime chown needed.
# A fresh named volume mounted here inherits this ownership and mode.
RUN groupadd -g 5000 snmp_ro \
    && useradd -u 5000 -g 5000 -M -s /usr/sbin/nologin -d /var/lib/snmp snmp_ro \
    && mkdir -p /var/lib/snmp /etc/snmp \
    && chown root:snmp_ro /var/lib/snmp \
    && chmod 2775 /var/lib/snmp

COPY docker/snmpd/entrypoint.sh /usr/local/bin/entrypoint.sh
COPY docker/snmpd/healthcheck.sh /usr/local/bin/healthcheck.sh
RUN chmod 0755 /usr/local/bin/entrypoint.sh /usr/local/bin/healthcheck.sh

WORKDIR /var/lib/snmp
EXPOSE 161/udp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
# Foreground (-f), log to stdout (-Lo). The listen address comes from the
# 'agentaddress' directive in the generated config (do NOT also pass it here,
# or snmpd tries to bind 161 twice and fails). snmpd starts as root only to
# bind the privileged port, then permanently drops to the unprivileged
# snmp_ro user/group (-u/-g) before serving any request.
CMD ["snmpd", "-f", "-Lo", "-u", "snmp_ro", "-g", "snmp_ro"]
