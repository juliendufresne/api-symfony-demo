# Removing Traefik and Replacing it with an Alternative Reverse Proxy

Step-by-step instructions for removing Traefik as the local reverse proxy and replacing it
with an alternative (e.g. Caddy standalone, nginx, or direct port exposure).

## Context

Traefik is a **shared, host-level reverse proxy** that runs in a separate Docker Compose
project (`ops/docker/traefik/compose.yaml`) and is started once for all local projects on
the machine. The `app` container does not expose ports directly to the host — instead it
registers with Traefik via Docker labels, and Traefik handles TLS termination and forwards
HTTPS traffic to the container on port 80.

Key points:

- The `traefik` Docker network is created by `ops/docker/traefik/compose.yaml` and declared
  `external: true` in `ops/docker/compose.yaml`
- mkcert certificates are mounted into Traefik from `~/.local/share/local-dev/certs`
- FrankenPHP (Caddy) runs on port 80 **inside** the container; Traefik terminates TLS and
  forwards to that port
- **Production does not use Traefik** — the AWS ALB handles TLS termination in production.
  Removing Traefik locally has no effect on the production deployment (see
  `301-infrastructure.md`)

> **PgAdmin note:** if you are also removing PgAdmin (see `README.md`), the `pgadmin` service
> in `ops/docker/compose.yaml` also carries Traefik labels — handle them together with the
> steps below.

---

## Option A — Replace with Caddy standalone (recommended)

FrankenPHP already embeds Caddy, so configuring the `app` container to handle TLS directly
avoids introducing a new tool. This is the recommended path for teams that want to keep
HTTPS locally.

### Step 1 — Remove Traefik labels from `ops/docker/compose.yaml`

In the `app` service, delete the entire `labels:` block:

```yaml
# DELETE this block from the app service:
labels:
  - 'traefik.enable=true'
  - 'traefik.docker.network=traefik'
  - 'traefik.http.routers.${PROJECT_NAME:-app}.rule=Host(`${DOMAIN:-app.localhost}`)'
  - 'traefik.http.routers.${PROJECT_NAME:-app}.tls=true'
  - 'traefik.http.routers.${PROJECT_NAME:-app}.entrypoints=websecure'
  - 'traefik.http.services.${PROJECT_NAME:-app}.loadbalancer.server.port=80'
```

### Step 2 — Remove the `traefik` network from `ops/docker/compose.yaml`

In the `app` service `networks:` list, remove `traefik`:

```yaml
# BEFORE:
networks:
  - traefik
  - app

# AFTER:
networks:
  - app
```

Delete the `traefik` network declaration at the bottom of the file:

```yaml
# DELETE this block:
networks:
  traefik:
    external: true # Created by ops/docker/traefik/compose.yaml
```

Keep the `app` network declaration:

```yaml
networks:
  app:
    driver: bridge
```

### Step 3 — Add a port mapping to the `app` service

```yaml
# Add to the app service:
ports:
  - '443:443'
  - '80:80'
```

> **Multi-project note:** this creates a host port conflict if multiple projects run
> simultaneously. Use different host ports per project (e.g. `"4430:443"`, `"8080:80"`) for
> multi-instance setups — see `103-multiple-instances.md`.

### Step 4 — Configure Caddy/FrankenPHP to handle TLS

Mount your mkcert certificates into the container. Add to the `app` service `volumes:`:

```yaml
volumes:
  - ../:/app
  - caddy_data:/data
  - caddy_config:/config
  - ${HOME}/.local/share/local-dev/certs:/certs:ro
```

Update `ops/docker/app/Caddyfile.development` to terminate TLS directly. The existing file
has `auto_https off` (Traefik handled TLS previously) and listens on `:{$PORT:80}`. Replace
the entire file with:

```
{
    frankenphp {
        worker {
            file /app/public/index.php
            watch
        }
    }

    order php_server before file_server
}

{$DOMAIN:app.localhost} {
    tls /certs/{$DOMAIN:app.localhost}.pem /certs/{$DOMAIN:app.localhost}-key.pem

    root * /app/public

    header {
        X-Content-Type-Options "nosniff"
        X-Frame-Options "SAMEORIGIN"
        Referrer-Policy "strict-origin-when-cross-origin"
        -Server
    }

    php_server {
        resolve_root_symlink false
    }

    log {
        output stdout
        format json
    }
}
```

Key changes from the original file:

- `auto_https off` removed — Caddy now manages TLS directly
- `:{$PORT:80}` vhost replaced with `{$DOMAIN:app.localhost}` and a `tls` directive pointing
  to the mkcert certificates
- `php_server` is retained — FrankenPHP serves PHP directly; **do not use `reverse_proxy`**

### Step 5 — Stop and remove the Traefik container

```bash
docker compose -f ops/docker/traefik/compose.yaml down
```

> **Shared infrastructure warning:** `ops/docker/traefik/compose.yaml` is a shared file. If
> other projects on this machine still use Traefik, do **not** remove the file or the
> container — those projects depend on it. Only remove Traefik when no other projects on the
> host use it.

### Step 6 — Optional: remove `make cert`

The `make cert` target in `Makefile` calls `dev-tools/bin/cert-generate` and is only needed
for Traefik's certificate setup. Once Caddy handles TLS directly (using certificates mounted
via the `volumes:` block above), `make cert` is no longer required. Remove the target from
`Makefile` as a cleanup step.

Also update `docs/101-dev-setup.md` — it references `make cert` as part of developer
onboarding. Replace or remove the section that tells developers to run `make cert` before
`make up`.

---

## Option B — Direct port exposure (simplest, development-only)

This option removes TLS entirely and exposes the app on a plain HTTP port. It is suitable
for environments where HTTPS is not required locally.

### Step 1 — Add a port mapping to the `app` service

```yaml
# Add to the app service in ops/docker/compose.yaml:
ports:
  - '8080:80'
```

Access the app at `http://localhost:8080`.

### Step 2 — Remove Traefik labels and network

Follow Steps 1 and 2 from Option A above to remove the `labels:` block and the `traefik`
network references from `ops/docker/compose.yaml`.

### Step 3 — Stop Traefik (if no other projects use it)

```bash
docker compose -f ops/docker/traefik/compose.yaml down
```

After stopping, verify no other services on this machine register with Traefik before
considering removal of `ops/docker/traefik/compose.yaml`. Repoint any remaining services to
the equivalent of `ops/docker/compose.yaml`:

```yaml
# ops/docker/compose.yaml
networks:
  app:
    driver: bridge
```

---

## Verification

**1. Application starts:**

```bash
docker compose --env-file ops/docker/.env -f ops/docker/compose.yaml up -d
docker compose --env-file ops/docker/.env -f ops/docker/compose.yaml ps
```

All services should show `running` or `healthy`.

**2. HTTPS responds (Option A):**

```bash
curl -k https://${DOMAIN:-app.localhost}/health
```

Expected: `200 OK` with a JSON body.

**3. HTTP responds (Option B):**

```bash
curl http://localhost:8080/health
```

Expected: `200 OK` with a JSON body.

**4. All tests pass:**

```bash
make test-php-functional
```

---

## Note on production

Traefik is used **only for local development**. In production, TLS termination is handled by
the AWS Application Load Balancer (ALB) with an ACM wildcard certificate. Removing Traefik
locally has no effect whatsoever on the production deployment. See `301-infrastructure.md`
for the full production architecture.
