# ADR-004: Runtime Environment Variable Injection — No `composer dump-env prod`

**Status:** Accepted<br> **Deciders:** Tech Lead

## Context

Symfony's official production deployment guide recommends running
`composer dump-env prod` as part of every production build. The command reads
the project's `.env` files and compiles them into a single `.env.local.php` PHP
file. When Symfony's Runtime component finds this file at startup, it skips all
dotenv file parsing and uses the compiled values as defaults — with real OS
environment variables still taking precedence.

This project builds one Docker image per commit. That same image is promoted
through preview environments, staging, and production without being rebuilt.
Each environment receives its own configuration (database credentials,
`APP_SECRET`, feature flags, etc.) via ECS task-definition environment variables
sourced from AWS SSM Parameter Store.

The question is whether `composer dump-env prod` belongs in the Docker build
stage.

## Options Considered

### Option 1 — Run `composer dump-env prod` in the build stage

At build time, `composer dump-env prod` reads `.env` (the committed template,
which contains only safe non-secret defaults) and generates `.env.local.php`.
The file is baked into the image and copied into the production stage. At
runtime, ECS-injected environment variables override every value in
`.env.local.php`.

**Pros:**

- Follows the Symfony official recommendation verbatim
- Disables dotenv file-searching at container startup (minor performance gain)

**Cons:**

- The baked `.env.local.php` contains dev defaults (`APP_SECRET=''`,
  `DATABASE_URL` pointing to a dev host, etc.). If ECS fails to inject a
  variable, the app silently uses the stale dev default instead of failing with
  a clear "missing env var" error. Silent misconfiguration is harder to diagnose
  than an immediate startup crash.
- The Symfony performance argument targets servers that parse `.env` on every
  request. This project runs FrankenPHP in worker mode: env vars are read once
  at worker startup, not per request. The gain is negligible.
- Creates a misleading artefact: developers reading the image or inspecting
  container startup may see `.env.local.php` values and think they are the
  authoritative config, not realising real values come from SSM.

### Option 2 — Rely entirely on ECS runtime injection (no `dump-env prod`)

All `.env*` files are excluded from the Docker build context via
`.dockerignore`. The production image contains no `.env` or `.env.local.php`. At
container startup, Symfony's dotenv component searches for `.env` files, finds
none, and falls through to the real OS environment variables injected by ECS.

**Pros:**

- A missing or misconfigured ECS environment variable causes an immediate
  startup failure, not a silent fallback to a dev default
- The image is genuinely environment-agnostic: the same artefact is deployed to
  preview, staging, and production with no ambiguity about where config comes
  from
- No dotenv files to maintain or audit inside the image

**Cons:**

- Does not follow the Symfony official recommendation literally
- Marginally slower worker startup (dotenv file-search that finds nothing), but
  this is unmeasurable in practice under FrankenPHP worker mode

## Decision

Option 2. The production image contains no `.env` files and no `.env.local.php`.
All runtime configuration is injected exclusively by ECS via AWS SSM Parameter
Store. `composer dump-env prod` is not run during the build.

## Consequences

- **Fail-fast on misconfiguration.** A missing ECS environment variable causes
  Symfony to throw at container startup rather than silently falling back to a
  dev default. This is the correct failure mode for a containerised application.
- **Single artefact, multiple environments.** The same Docker image is deployed
  to preview, staging, and production without modification. Environment
  differences are expressed entirely in ECS task definitions.
- **`.dockerignore` excludes all `.env*` files.** This is intentional and must
  not be relaxed without revisiting this decision.
- **If `dump-env prod` is ever required** (e.g. because a future framework
  version changes dotenv behaviour), the correct approach is to generate
  `.env.local.php` from real environment-specific values at deploy time, not
  from the template defaults at build time. That would require a build-per-
  environment pipeline, which is a separate architectural decision.
