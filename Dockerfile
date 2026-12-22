FROM ghcr.io/astral-sh/uv:python3.14-alpine AS builder

ENV UV_SYSTEM_PYTHON=1 \
    UV_BREAK_SYSTEM_PACKAGES=1 \
    UV_LINK_MODE=copy \
    UV_COMPILE_BYTECODE=1 \
    UV_PYTHON_DOWNLOADS=never

WORKDIR /app
RUN apk add --no-cache \
        build-base \
        cargo \
        krb5-dev \
        libffi-dev \
        librsync-dev \
        libxml2-dev \
        libxslt-dev \
        openssl-dev


# Trick for passing as a warning this build message and gets netifaces installed:
#    initialization of 'int' from 'void *' makes integer from pointer without a cast [-Wint-conversion]
# Runtime dependencies, based on https://gitlab.com/duplicity/duplicity/-/blob/master/requirements.txt
RUN --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    --mount=type=cache,target=/root/.cache/uv \
    --mount=type=cache,target=/root/.cargo \
    uv export \
        --frozen \
        --no-dev \
        --no-emit-project \
        --extra duplicity \
        --format requirements-txt \
        --output-file /tmp/requirements.txt \
    && CFLAGS="-Wno-int-conversion" uv pip install netifaces \
    && uv pip install -r /tmp/requirements.txt

FROM ghcr.io/astral-sh/uv:python3.14-alpine AS base

ENV CRONTAB_15MIN='*/15 * * * *' \
    CRONTAB_HOURLY='0 * * * *' \
    CRONTAB_DAILY='0 2 * * MON-SAT' \
    CRONTAB_WEEKLY='0 1 * * SUN' \
    CRONTAB_MONTHLY='0 5 1 * *' \
    DST='' \
    EMAIL_FROM='' \
    EMAIL_SUBJECT='Backup report: {hostname} - {periodicity} - {result}' \
    EMAIL_TO='' \
    JOB_300_WHAT='backup' \
    JOB_300_WHEN='daily' \
    OPTIONS='' \
    OPTIONS_EXTRA='--metadata-sync-mode partial' \
    SMTP_HOST='smtp' \
    SMTP_PORT='25' \
    SMTP_USER='' \
    SMTP_PASS='' \
    SMTP_TLS='' \
    SMTP_REPORT_SUCCESS='1' \
    SRC='/mnt/backup/src'

ENTRYPOINT [ "/usr/local/bin/entrypoint" ]
CMD ["/usr/sbin/crond", "-fd8"]

# Runtime dependencies
RUN apk add --no-cache \
        ca-certificates \
        dbus \
        gettext \
        gnupg \
        krb5-libs \
        lftp \
        libffi \
        librsync \
        ncftp \
        openssh \
        openssl \
        rsync \
        tzdata

# Default backup source directory
RUN mkdir -p "$SRC"

# Preserve cache among containers
VOLUME [ "/root" ]

COPY --from=builder /usr/local/lib/python3.14/site-packages /usr/local/lib/python3.14/site-packages
COPY --from=builder /usr/local/bin /usr/local/bin

COPY system_files/ /
RUN chmod a+rx /usr/local/bin/*

FROM base AS s3
ENV JOB_500_WHAT='dup full $SRC $DST' \
    JOB_500_WHEN='weekly' \
    OPTIONS_EXTRA='--metadata-sync-mode partial --full-if-older-than 1W --file-prefix-archive archive-$(hostname -f)- --file-prefix-manifest manifest-$(hostname -f)- --file-prefix-signature signature-$(hostname -f)- --s3-european-buckets --s3-multipart-chunk-size 10 --s3-use-new-style'


FROM base AS docker
RUN apk add --no-cache docker-cli


FROM docker AS docker-s3
ENV JOB_500_WHAT='dup full $SRC $DST' \
    JOB_500_WHEN='weekly' \
    OPTIONS_EXTRA='--metadata-sync-mode partial --full-if-older-than 1W --file-prefix-archive archive-$(hostname -f)- --file-prefix-manifest manifest-$(hostname -f)- --file-prefix-signature signature-$(hostname -f)- --s3-european-buckets --s3-multipart-chunk-size 10 --s3-use-new-style'


FROM base AS postgres

ENV DB_VERSION="19" \
    APK_POSTGRES_DIR="/opt/postgresql-client-collection"

RUN apk add --no-cache grep libpq postgresql-common

# To get support for psql 9.6 need create the folder for 9.6, use alpine 3.6 and use these lines:
# echo "http://dl-cdn.alpinelinux.org/alpine/v3.6/main" > psql_repos
# apk fetch --no-cache --repositories-file psql_repos postgresql-client postgresql-dev -o "$APK_POSTGRES_DIR/9.6"
RUN set -eux; \
    mkdir -p \
        "$APK_POSTGRES_DIR/10" \
        "$APK_POSTGRES_DIR/11" \
        "$APK_POSTGRES_DIR/12" \
        "$APK_POSTGRES_DIR/13" \
        "$APK_POSTGRES_DIR/14" \
        "$APK_POSTGRES_DIR/15" \
        "$APK_POSTGRES_DIR/16" \
        "$APK_POSTGRES_DIR/17" \
        "$APK_POSTGRES_DIR/18" \
        "$APK_POSTGRES_DIR/19"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.8/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql-client -o "$APK_POSTGRES_DIR/10"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.10/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql-client -o "$APK_POSTGRES_DIR/11"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.12/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql-client -o "$APK_POSTGRES_DIR/12"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.14/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql-client -o "$APK_POSTGRES_DIR/13"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.17/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql14-client -o "$APK_POSTGRES_DIR/14"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.20/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql15-client -o "$APK_POSTGRES_DIR/15"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.21/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql16-client -o "$APK_POSTGRES_DIR/16"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.22/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql17-client -o "$APK_POSTGRES_DIR/17"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.23/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql18-client -o "$APK_POSTGRES_DIR/18"; \
    echo "http://dl-cdn.alpinelinux.org/alpine/v3.25/main" > psql_repos; \
    apk fetch --no-cache --repositories-file psql_repos postgresql19-client -o "$APK_POSTGRES_DIR/19"; \
    rm psql_repos;

ENV JOB_200_WHAT set -euo pipefail; psql -0Atd postgres -c \"SELECT datname FROM pg_database WHERE NOT datistemplate AND datname != \'postgres\'\" | grep --null-data -E \"\$DBS_TO_INCLUDE\" | grep --null-data --invert-match -E \"\$DBS_TO_EXCLUDE\" | xargs -0tI DB pg_dump --dbname DB --no-owner --no-privileges --file \"\$SRC/DB.sql\"
ENV JOB_200_WHEN='daily weekly' \
    DBS_TO_INCLUDE='.*' \
    DBS_TO_EXCLUDE='$^' \
    PGHOST=db


FROM postgres AS postgres-s3
ENV JOB_500_WHAT='dup full $SRC $DST' \
    JOB_500_WHEN='weekly' \
    OPTIONS_EXTRA='--metadata-sync-mode partial --full-if-older-than 1W --file-prefix-archive archive-$(hostname -f)- --file-prefix-manifest manifest-$(hostname -f)- --file-prefix-signature signature-$(hostname -f)- --s3-european-buckets --s3-multipart-chunk-size 10 --s3-use-new-style'


FROM postgres-s3 AS postgres-multi
ENV DST='multi' \
    OPTIONS_EXTRA='--metadata-sync-mode partial --full-if-older-than 1W --file-prefix-archive archive-$(hostname -f)- --file-prefix-manifest manifest-$(hostname -f)- --file-prefix-signature signature-$(hostname -f)-' \
    OPTIONS_EXTRA_S3='--s3-european-buckets --s3-multipart-chunk-size 10 --s3-use-new-style'
