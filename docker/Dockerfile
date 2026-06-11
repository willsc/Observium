# Observium Community Edition — production container
# Debian 12 (bookworm) + PHP 8.2, Apache (mod_php), cron and supervisor.
FROM debian:12-slim

LABEL org.opencontainers.image.title="Observium Community" \
      org.opencontainers.image.description="Observium network monitoring platform" \
      org.opencontainers.image.source="https://www.observium.org/"

ENV DEBIAN_FRONTEND=noninteractive \
    APACHE_LOG_DIR=/var/log/apache2 \
    OBSERVIUM_DIR=/opt/observium

# Runtime dependencies from the official Debian 12 install guide, plus the
# tooling the container needs (apache, cron, supervisor, curl for healthchecks).
RUN apt-get update && apt-get install -y --no-install-recommends \
        libapache2-mod-php8.2 \
        php8.2-cli php8.2-mysql php8.2-gd php8.2-bcmath php8.2-mbstring \
        php8.2-opcache php8.2-apcu php8.2-curl php8.2-snmp \
        php-pear \
        snmp fping \
        mariadb-client \
        python3-mysqldb python-is-python3 python3-pymysql \
        rrdtool whois mtr-tiny ipmitool graphviz imagemagick \
        apache2 cron supervisor \
        wget curl ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/*

# Download and unpack the latest Observium Community release.
# Pin a specific tarball URL here if you need reproducible builds.
ARG OBSERVIUM_URL=http://www.observium.org/observium-community-latest.tar.gz
RUN mkdir -p /opt \
    && wget -q "${OBSERVIUM_URL}" -O /tmp/observium.tar.gz \
    && tar -xzf /tmp/observium.tar.gz -C /opt \
    && rm /tmp/observium.tar.gz \
    && mkdir -p ${OBSERVIUM_DIR}/rrd ${OBSERVIUM_DIR}/logs \
    && chown -R www-data:www-data ${OBSERVIUM_DIR}/rrd ${OBSERVIUM_DIR}/logs

# Apache: enable rewrite + the Observium vhost, disable the default site,
# and stream logs to the container stdout/stderr.
COPY docker/apache-observium.conf /etc/apache2/sites-available/observium.conf
RUN a2enmod rewrite \
    && a2dissite 000-default \
    && a2ensite observium \
    && printf 'ServerName localhost\n' > /etc/apache2/conf-available/servername.conf \
    && a2enconf servername \
    && ln -sf /dev/stdout /var/log/apache2/access.log \
    && ln -sf /dev/stderr /var/log/apache2/error.log

# PHP tuning for both the apache (web) and cli (poller/discovery) SAPIs.
COPY docker/php-observium.ini /etc/php/8.2/apache2/conf.d/99-observium.ini
COPY docker/php-observium.ini /etc/php/8.2/cli/conf.d/99-observium.ini

# Cron schedule (poller / discovery / housekeeping).
COPY docker/observium-cron /etc/cron.d/observium
RUN chmod 0644 /etc/cron.d/observium

COPY docker/supervisord.conf /etc/supervisor/conf.d/observium.conf
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

WORKDIR ${OBSERVIUM_DIR}
EXPOSE 80

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["supervisord", "-n", "-c", "/etc/supervisor/supervisord.conf"]
