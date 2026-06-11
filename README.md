# Observium — Production Docker Deployment

A self-contained, production-ready Docker deployment of
[Observium Community Edition](https://www.observium.org/) (network monitoring),
orchestrated with Docker Compose.

It runs two services:

| Service | Image | Role |
| ------- | ----- | ---- |
| `db`    | `mariadb:11.4` | Database, tuned for Observium |
| `app`   | built from `docker/Dockerfile` | Apache + PHP 8.2 web UI, plus the poller/discovery/housekeeping cron jobs (via supervisor) |

Persistent data lives in named volumes: `db_data` (database), `rrd_data`
(time-series graphs) and `app_logs`.

## Quick start

```bash
cd /opt/Observium
cp .env.example .env
# Edit .env and set strong, unique passwords (see notes below)
$EDITOR .env

docker compose build
docker compose up -d
docker compose logs -f app   # watch first-time schema init
```

When the `app` container reports it is healthy, open the UI:

- URL: `http://<host>:8668/` (or your configured `HTTP_PORT` / `BASE_URL`)
- Login: the `ADMIN_USER` / `ADMIN_PASS` from your `.env`

Then add your first device from **Devices → Add Device** in the UI, or:

```bash
docker compose exec app /opt/observium/add_device.php <hostname> <community> v2c
docker compose exec app /opt/observium/discovery.php -h all
docker compose exec app /opt/observium/poller.php -h all
```

## Configuration

All configuration is via `.env` (see `.env.example` for the full list):

| Variable | Default | Purpose |
| -------- | ------- | ------- |
| `DB_ROOT_PASS` | — | MariaDB root password |
| `DB_NAME` / `DB_USER` / `DB_PASS` | `observium` | Application database credentials |
| `HTTP_PORT` | `8668` | Host port for the web UI |
| `BASE_URL` | `http://localhost:8668/` | Public URL of the UI (set to your https URL behind a proxy) |
| `SNMP_COMMUNITY` | `public` | Default community for new devices |
| `ADMIN_USER` / `ADMIN_PASS` | `admin` / — | Initial admin user, created **only on first boot** |
| `TZ` | `UTC` | Container timezone |
| `OBSERVIUM_URL` | latest community tarball | Pin a specific release for reproducible builds |

`config.php` is generated from these variables by the container entrypoint on
every start — do not edit it inside the container. To inject extra raw PHP
settings, set the `EXTRA_CONFIG` environment variable on the `app` service.

> **Password note:** values are embedded into the generated `config.php`; avoid
> single-quote (`'`) characters in passwords.

## How it works

- **Image build** (`docker/Dockerfile`) installs the dependencies from the
  official Debian 12 install guide and downloads the Observium community tarball.
- **Entrypoint** (`docker/entrypoint.sh`) renders `config.php`, waits for the
  database, applies/upgrades the schema (`discovery.php -u`), fixes data-dir
  ownership, and creates the admin user on first boot.
- **Supervisor** runs Apache and `cron` in the foreground. The cron schedule
  (`docker/observium-cron`) runs the poller every 5 minutes, discovery for new
  hosts every 5 minutes, full discovery every 6 hours, and nightly housekeeping.

## Operations

```bash
# Status / logs
docker compose ps
docker compose logs -f app
docker compose exec app tail -f /opt/observium/logs/poller.log

# Run a manual poll / discovery
docker compose exec app /opt/observium/poller.php -h all
docker compose exec app /opt/observium/discovery.php -h all

# Add / manage users
docker compose exec app /opt/observium/adduser.php <user> <pass> 10

# Update to a newer Observium release (schema migrates automatically on boot)
docker compose build --no-cache app
docker compose up -d app
```

### Backups

Back up the database and the RRD time-series data:

```bash
# Database
docker compose exec db sh -c \
  'exec mariadb-dump -uroot -p"$MARIADB_ROOT_PASSWORD" --single-transaction observium' \
  > observium-db-$(date +%F).sql

# RRD volume (graphs)
docker run --rm -v observium_rrd_data:/rrd -v "$PWD":/backup alpine \
  tar czf /backup/observium-rrd-$(date +%F).tar.gz -C /rrd .
```

(The volume name is prefixed with the compose project name, by default the
directory name — verify with `docker volume ls`.)

## Production notes

- **TLS / reverse proxy:** this stack serves plain HTTP on `HTTP_PORT`. Put it
  behind a TLS-terminating reverse proxy (nginx/Traefik/Caddy) and set
  `BASE_URL` to the public `https://` URL.
- **Secrets:** `.env` is git-ignored. For stronger secret handling, switch the
  `*_PASS` variables to Docker/compose secrets.
- **Resources:** raise `innodb_buffer_pool_size` in
  `docker/mariadb/observium.cnf` for larger installs (≈70% of the db
  container's memory).
- **SNMP traps / syslog:** trap and syslog integration require additional
  listeners (snmptrapd / a syslog ingestor) and are not enabled by default.
