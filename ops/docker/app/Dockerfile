# ops/docker/app/Dockerfile
# FrankenPHP 1.12.4 with PHP 8.5.7
# Five-stage build: base -> vendor -> build -> dev / production
# Production is the last (default) stage — building without --target produces the production image
#
# Extensions already compiled into dunglas/frankenphp (no install needed):
#   ctype, curl, dom, fileinfo, iconv, json, mbstring, openssl, posix, simplexml,
#   sodium, xml, xmlreader, xmlwriter, Zend OPcache

# =============================================================================
# Stage: base — shared runtime foundation
# No build tools (git, Composer) — those live only in vendor/build/dev stages.
# Do NOT set WORKDIR — compose.yaml controls this for dev via working_dir: /app
# =============================================================================
FROM dunglas/frankenphp@sha256:2040a5cee5838f4113ae66f9601432b9fedbf193f56c04f6062c6670c4dd267a AS base

# Runtime system dependencies only
# unzip: Composer archive extraction fallback (zip PHP extension not needed alongside this)
# postgresql-client: psql binary for ops/debugging via ECS Exec; not used by PHP at runtime
# --
# PHP extensions — runtime only, no dev tools
# apcu: in-process key/value cache; effective in FrankenPHP worker mode (workers are long-lived)
# bcmath: required by symfony/uid (UUID/ULID) and arbitrary-precision arithmetic
RUN apk add --no-cache \
        unzip \
        postgresql-client \
        bash \
    && \
    install-php-extensions \
        apcu \
        bcmath \
        intl \
        mbstring \
        pdo_pgsql \
        pgsql

# Non-root service account used by the production stage.
# Created in base so the UID/GID is consistent across all stages.
RUN addgroup -g 1001 -S app && adduser -u 1001 -S -G app app

# No PHP ini files here — vendor and build stages only run Composer CLI operations
# and do not need runtime tuning. Each runtime stage (dev, production) owns its
# complete PHP configuration explicitly.

# =============================================================================
# Stage: vendor — resolves and installs production Composer dependencies
#
# Deliberately isolated from source code so this layer is only invalidated
# when composer.json or composer.lock changes, not on every source edit.
#
# --no-scripts: Symfony auto-scripts (cache:clear, assets:install) call bin/console
#   which requires DATABASE_URL, APP_SECRET, and other runtime env vars unavailable
#   at build time. Cache is generated on first worker boot when env vars are injected.
#   See: https://symfony.com/doc/current/deployment.html
# --no-autoloader: source tree not yet present; autoloader generated in build stage.
#
# If `composer audit` fails, you cannot build the dev or production image.
# To update a vulnerable package without a working dev image:
#   docker run --rm -v "$(pwd):/app" -w /app composer:latest composer update vendor/package
# =============================================================================
FROM base AS vendor

RUN apk add --no-cache git
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
ENV COMPOSER_CACHE_DIR=/tmp/composer-cache

WORKDIR /app
COPY composer.json composer.lock ./

# Audit known vulnerabilities in the resolved dependency tree.
# Blocks both dev and production image builds on any published security advisory.
RUN --mount=type=cache,target=/tmp/composer-cache \
    composer install \
        --no-dev \
        --no-autoloader \
        --no-scripts \
        --no-interaction \
        --no-progress \
        --prefer-dist \
    && \
    composer audit --no-interaction

# =============================================================================
# Stage: build — merges source with vendor, generates optimised autoloader
#
# Source is copied from the build context (project root).
# Vendor is always taken from the vendor stage — never from the build context —
# so a local vendor/ directory in the working tree cannot corrupt the image.
# =============================================================================
FROM vendor AS build

# Copy full application source on top of composer.json/lock already present
COPY . ./

# Overwrite any vendor/ that may have arrived from the build context with the
# clean, audited vendor from the vendor stage. Must come after COPY . ./
COPY --from=vendor /app/vendor ./vendor/

RUN composer dump-autoload \
    --optimize \
    --no-dev \
    --no-interaction

# =============================================================================
# Stage: dev — derives from vendor (not build) so source edits don't rebuild it
#
# Parenting off vendor instead of build keeps application source edits from
# invalidating this stage: the pcov/xdebug extensions and the Symfony CLI are
# only recompiled/recopied when composer.json/composer.lock change. vendor still
# provides Composer, git, and the `composer audit` gate. No source is baked in —
# /app is supplied at runtime by the volume mount in compose.yaml (../../:/app).
# Run `composer install` inside the container after `docker compose up` to
# install dev dependencies into the mounted volume.
# Do NOT set USER — compose.yaml handles it via user: "${UID}:${GID}"
# =============================================================================
FROM vendor AS dev

# Dev PHP extensions
RUN install-php-extensions \
    pcov \
    xdebug

# Xdebug: install but disable by default — activated only via env var / IDE request
RUN printf "xdebug.mode=off\nxdebug.client_host=host.docker.internal\n" >> /usr/local/etc/php/conf.d/xdebug.ini

# Symfony CLI
COPY --link \
    --from=ghcr.io/symfony-cli/symfony-cli:latest \
    /usr/local/bin/symfony /usr/local/bin/symfony

# PHP configuration — applied after all extensions are installed.
# 10-security.ini uses disable_functions; install-php-extensions calls popen() internally
# so it must not be active before this point.
COPY ops/docker/app/conf.d/10-opcache.ini ops/docker/app/conf.d/10-security.ini /usr/local/etc/php/conf.d/

# Caddy storage directories — created here so the named volumes (caddy_data:/data,
# caddy_config:/config) are initialised with the right structure on first mount.
# chmod 777 because the container runs as HOST_UID:HOST_GID, which is unknown at build time.
RUN mkdir -p /data/caddy/locks /config/caddy && chmod -R 777 /data /config

# Caddyfile — worker mode with file watching for development
COPY ops/docker/app/Caddyfile.development /etc/frankenphp/Caddyfile

# =============================================================================
# Stage: production — runtime-only image; app compiled by build stage
# Contains: base layers + compiled /app. No Composer, no git, no build tooling.
# =============================================================================
FROM base AS production

# Complete PHP configuration for production in one layer
COPY ops/docker/app/conf.d/10-opcache.ini ops/docker/app/conf.d/10-security.ini ops/docker/app/conf.d/20-opcache-prod.ini /usr/local/etc/php/conf.d/

# Production Caddyfile — worker mode without file watching
COPY ops/docker/app/Caddyfile.production /etc/frankenphp/Caddyfile

WORKDIR /app
# WORKDIR creates /app owned by root; chown so the app user can write cache/logs at runtime.
RUN chown app:app /app

COPY --from=build --chown=app:app /app /app

# Caddy writes to /data and /config even with auto_https off:
# autosave.json, instance.uuid, and storage lock files.
# Pre-create with correct ownership so the app user can write there.
RUN mkdir -p /app/var /data/caddy/locks /config/caddy && \
    chown -R app:app /app/var /data /config

USER app

HEALTHCHECK --interval=10s --timeout=5s --start-period=15s --retries=3 \
    CMD wget -q -O /dev/null http://localhost:${PORT:-80}/health || exit 1
