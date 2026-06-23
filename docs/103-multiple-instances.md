# Multiple instances

Run two or more clones of this project simultaneously on the same machine
without port or URL conflicts. All isolation is controlled by two `.env`
variables.

## How isolation works

| Variable       | Role                                                               | Constraint                                 |
| -------------- | ------------------------------------------------------------------ | ------------------------------------------ |
| `DOMAIN`       | Traefik routes traffic by `Host()` rule derived from this value    | Must end in `.localhost`                   |
| `PROJECT_NAME` | Docker Compose project name; scopes all container and volume names | Must match `[a-z0-9][a-z0-9_-]*` (no dots) |

Because Docker Compose namespaces containers and volumes under `PROJECT_NAME`,
two clones with distinct values are fully isolated at the Docker level. Traefik
routes by hostname — no host port mapping is used — so port conflicts do not
occur.

## Step-by-step setup

**Instance 1** is your existing clone (e.g. `DOMAIN=app.localhost`,
`PROJECT_NAME=app`). Follow these steps to create instance 2.

1. Clone the repository into a separate directory:

   ```bash
   git clone <repo-url> myproject2
   cd myproject2
   ```

2. Run setup with a unique domain:

   ```bash
   make install domain=myapp2.localhost
   ```

   `make install` writes `DOMAIN=myapp2.localhost` and `PROJECT_NAME=myapp2`
   into `.env.local`, generates a browser-trusted certificate for
   `myapp2.localhost` via mkcert, and installs Git hooks.

3. Start the instance:

   ```bash
   make up
   ```

4. Verify both instances respond without certificate warnings:
   - Instance 1: `https://app.localhost`
   - Instance 2: `https://myapp2.localhost`

## Database isolation

Postgres volumes are named after `PROJECT_NAME`. Two instances with different
`PROJECT_NAME` values have separate volumes — even if they use the same
`POSTGRES_DB`, `POSTGRES_USER`, and `POSTGRES_PASSWORD` values from `.env`, the
data is stored in distinct Docker volumes and does not intermix.

To make the separation explicit, override the database credentials in instance
2's `.env.local`:

```
POSTGRES_DB=myapp2
POSTGRES_USER=myapp2
POSTGRES_PASSWORD=myapp2
```

Leave credentials at their default (`app`) if you intentionally want two
frontends sharing one database — that requires both instances to use the same
`PROJECT_NAME`, which conflicts with isolation.

## Certificates

mkcert stores certificates in `~/.local/share/local-dev/certs`, keyed by domain.
Each unique `DOMAIN` value gets its own certificate. Running
`make install domain=myapp2.localhost` generates a certificate only for
`myapp2.localhost` — the existing `app.localhost` certificate is untouched.

## Troubleshooting

| Symptom                                             | Cause                                                                                 | Fix                                                                    |
| --------------------------------------------------- | ------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| "router already exists" in Traefik logs             | Two instances share the same `PROJECT_NAME`                                           | Set a unique `PROJECT_NAME` in `.env.local` of the second clone        |
| One instance stops responding when the other starts | Same `PROJECT_NAME` — containers overwrite each other                                 | Same fix as above                                                      |
| Certificate warning in browser                      | mkcert cert not generated for this domain                                             | Re-run `make cert` inside the second clone's directory                 |
| Port conflict reported by Docker                    | Not expected — all routing goes through Traefik by hostname, no host ports are mapped | Check for non-Traefik services using `ports:` in `docker/compose.yaml` |
