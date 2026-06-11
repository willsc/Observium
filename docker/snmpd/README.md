# SNMPv3 agent (`snmp-agent`)

A standalone, hardened [Net-SNMP](http://www.net-snmp.org/) `snmpd` container that
exposes the full MIB tree **read-only over SNMPv3 authPriv** (authentication +
encryption). SNMP v1/v2c are not configured at all. It is intended as a
monitored target for the Observium stack in this repo.

## Design / hardening

- **SNMPv3 authPriv only** — `rouser <user> priv`; no `rocommunity`/v1/v2c.
- **Read-only** — exposes `.1` (whole tree) via a read view; no write access.
- **Runs unprivileged** — `snmpd` binds UDP/161 as root then drops to a fixed
  non-root user (`snmp_ro`, UID/GID 5000). The container drops *all* Linux
  capabilities except `NET_BIND_SERVICE`, `SETUID`, `SETGID` (the last two only
  so snmpd can drop privileges) and sets `no-new-privileges`.
- **No secrets baked into the image** — credentials are read from the
  environment at start; the config is rendered by `entrypoint.sh` and the
  rendered `/etc/snmp/snmpd.conf` (which holds the passphrases) is `0640`.
- **Stateless & deterministic identity** — the engineID is pinned
  (`SNMP_V3_ENGINE_ID`) and the v3 user is (re)defined from config on every
  boot, so the user's localized keys are identical across restarts/recreates.
  No volume or persisted state is needed. (Note: snmpd reads its config as root
  before dropping privileges, so the user is defined in the root-readable
  `/etc/snmp/snmpd.conf`, not in snmpd's `0600` persistent store — otherwise it
  would be unreadable on restart and the user would vanish.)
- **Real healthcheck** — performs an actual SNMPv3 authPriv `snmpget` of
  `sysUpTime.0` against itself.

## Configuration

Set these in your `.env` (see `.env.example`):

| Variable | Default | Notes |
|---|---|---|
| `SNMP_V3_USER` | `observium` | USM security name |
| `SNMP_V3_AUTH_PROTO` | `SHA-256` | `MD5\|SHA\|SHA-224\|SHA-256\|SHA-384\|SHA-512` |
| `SNMP_V3_AUTH_PASS` | — | **required**, ≥ 8 chars |
| `SNMP_V3_PRIV_PROTO` | `AES` | `DES\|AES\|AES-192\|AES-256` |
| `SNMP_V3_PRIV_PASS` | — | **required**, ≥ 8 chars |
| `SNMP_LOCATION` / `SNMP_CONTACT` / `SNMP_SYSNAME` | `Docker` / `admin@example.com` / `snmp-agent` | sysLocation/sysContact/sysName |
| `SNMP_V3_ENGINE_ID` | `snmp-agent` | Pinned engineID; keep constant for the agent's life |
| `SNMP_BIND_ADDRESS` / `SNMP_PORT` | `127.0.0.1` / `161` | host publish (Observium does not need it) |

> Passphrases must not contain a single quote (`'`) — same constraint as the
> rest of this stack's `.env`.

## Run

This agent ships as its own compose file, `docker-compose.snmpd.yml`, which
attaches to the main Observium stack's network. Bring the main stack up first.

```bash
docker compose up -d                                       # main stack (db + app)
docker compose -f docker-compose.snmpd.yml up -d --build    # this agent
docker compose -f docker-compose.snmpd.yml logs -f
```

Verify from the host (when published to loopback):

```bash
snmpget -v3 -l authPriv -u observium \
  -a SHA-256 -A "$SNMP_V3_AUTH_PASS" \
  -x AES     -X "$SNMP_V3_PRIV_PASS" \
  127.0.0.1 .1.3.6.1.2.1.1.1.0
```

## Add it to Observium

In the Observium UI: **Devices → Add Device**, choose **SNMPv3**, then:

- **Hostname:** `snmp-agent`
- **Auth level:** `authPriv`
- **Auth user / Auth password:** `SNMP_V3_USER` / `SNMP_V3_AUTH_PASS`
- **Auth algorithm:** matches `SNMP_V3_AUTH_PROTO`
- **Crypto password / algorithm:** `SNMP_V3_PRIV_PASS` / `SNMP_V3_PRIV_PROTO`

## Rotating credentials

The agent is stateless — the user is re-derived from config on every boot — so
rotation is just edit-and-restart:

```bash
# edit SNMP_V3_AUTH_PASS / SNMP_V3_PRIV_PASS (etc.) in .env, then:
docker compose -f docker-compose.snmpd.yml up -d --force-recreate
```

Then update the device's credentials in Observium to match.
