# Removing PostgreSQL and Replacing it with a Different Database Engine

Step-by-step instructions for removing PostgreSQL from the local Docker environment,
application configuration, and infrastructure, and replacing it with a different engine.

## Prerequisites

Before starting:

- Choose your target database engine and confirm Doctrine DBAL supports it (see
  [Doctrine DBAL docs](https://www.doctrine-project.org/projects/doctrine-dbal/en/current/reference/configuration.html))
- Note the Doctrine driver name you will use (e.g. `pdo_mysql`, `pdo_sqlite`, `pdo_sqlsrv`)
- Ensure you have `terraform` CLI available if you manage production infrastructure with the
  bundled Terraform configuration
- Make a branch — these changes touch Docker, environment files, PHP configuration, and
  Terraform

---

## Step 1 — Remove the PostgreSQL and PgAdmin services from Docker Compose

Edit `ops/docker/compose.yaml`.

**Remove the `db` service block:**

```yaml
# DELETE this entire block:
db:
  image: postgres:18-alpine
  environment:
    POSTGRES_DB: ${POSTGRES_DB:-app}
    POSTGRES_USER: ${POSTGRES_USER:-app}
    POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:-app}
  ports:
    - '${POSTGRES_PORT:-5432}:5432'
  volumes:
    - db_data:/var/lib/postgresql
  networks:
    - app
  healthcheck:
    test:
      [
        'CMD-SHELL',
        'pg_isready -U ${POSTGRES_USER:-app} -d ${POSTGRES_DB:-app}',
      ]
    interval: 5s
    timeout: 5s
    retries: 5
```

**Remove the `pgadmin` service block** (it depends on `db` and cannot run without it):

```yaml
# DELETE this entire block:
pgadmin:
  image: dpage/pgadmin4
  # ... full block
  depends_on:
    db:
      condition: service_healthy
```

Also delete the PgAdmin configuration directory:

```bash
rm -rf ops/docker/pgadmin/
```

**Remove the `db_data` and `pgadmin_data` volume declarations:**

```yaml
# In the volumes: section, DELETE:
db_data:
pgadmin_data:
```

After editing, the `volumes:` section should contain only:

```yaml
volumes:
  caddy_data:
  caddy_config:
```

**Remove the `db` entry from the `app` service `depends_on`:**

```yaml
# In the app service, DELETE the entire depends_on block:
depends_on:
  db:
    condition: service_healthy
```

**Note on the `app` network:** the `app` bridge network is still needed if your replacement
database runs as a separate container on the same host. Keep the `app` network declaration
and the `app` entry in the `app` service `networks` list unless your replacement database is
external.

---

## Step 2 — Update `ops/docker/.env`

Remove all PostgreSQL and database role variables:

```bash
# DELETE: master PostgreSQL image variables
POSTGRES_USER=postgres
POSTGRES_PASSWORD=postgres
POSTGRES_DB=postgres
POSTGRES_PORT=5432

# DELETE: application database name and schema
DB_NAME=app_dev
DB_SCHEMA=app

# DELETE: admin role (runs migrations)
DB_ROLE_ADMIN=admin_role
DB_ROLE_ADMIN_PASSWORD=admin_secret

# DELETE: app runtime role
DB_ROLE_APP=app_role
DB_ROLE_APP_PASSWORD=app_secret
```

Add any connection variables your replacement driver requires (e.g. `MYSQL_DATABASE`,
`MYSQL_USER`, `MYSQL_PASSWORD` if running MySQL in a container).

---

## Step 3 — Update `.env`

Replace `DATABASE_URL` and `ADMIN_DATABASE_URL` DSNs. Examples for common engines:

| Engine     | Example DSN                                                                     |
| ---------- | ------------------------------------------------------------------------------- |
| MySQL 8    | `mysql://user:password@127.0.0.1:3306/dbname?serverVersion=8.0&charset=utf8mb4` |
| SQLite     | `sqlite:///%kernel.project_dir%/var/app.db`                                     |
| SQL Server | `mssql://user:password@127.0.0.1:1433/dbname`                                   |

The `ADMIN_DATABASE_URL` is a PostgreSQL-specific role-split convention for running
migrations with elevated privileges. If your replacement engine does not require two
connection tiers, remove it entirely and update `Makefile` to use only `DATABASE_URL`.

---

## Step 4 — Swap the Doctrine driver

**Install a driver-specific package only if your target engine requires one:**

`doctrine/doctrine-bundle` includes `doctrine/dbal`, which supports all standard PDO drivers
(`pdo_mysql`, `pdo_sqlite`, etc.) out of the box. The only case requiring an extra package is
SQL Server:

```bash
# SQL Server only:
composer require doctrine/dbal microsoft/microsoft-graph
```

**Update `config/packages/doctrine.yaml`:**

- Change `driver: pdo_pgsql` to your target driver (or let Doctrine infer it from the DSN)
- Remove `Doctrine\DBAL\Platforms\PostgreSQLPlatform: identity` from
  `identity_generation_preferences` — this is a PostgreSQL-specific SERIAL/SEQUENCE hint
- Remove the `admin:` connection under `when@test:` — this is the PostgreSQL role-split
  convention for running migrations as a privileged user during tests; it is not needed for
  single-role engines

Example for MySQL:

```yaml
doctrine:
  dbal:
    default_connection: default
    connections:
      default:
        url: '%env(resolve:DATABASE_URL)%'
        profiling_collect_backtrace: '%kernel.debug%'
  orm:
    default_entity_manager: default
    entity_managers:
      default:
        connection: default
        naming_strategy: doctrine.orm.naming_strategy.underscore
        auto_mapping: true
        mappings:
          App:
            is_bundle: false
            dir: '%kernel.project_dir%/src'
            prefix: 'App\'
            alias: App
```

---

## Step 5 — Update Terraform (production)

> Skip this step if you are not using the bundled Terraform infrastructure.

All Terraform files live in `ops/infra/`.

**Remove the RDS module blocks** from `ops/infra/environments/staging/main.tf` and
`ops/infra/environments/production/main.tf`:

```hcl
# DELETE in staging/main.tf and production/main.tf:
module "rds_staging" { ... }   # or module "rds_production"

# DELETE all output references passed to ECS modules:
db_url_parameter_arn            = module.rds_staging.ssm_db_url_parameter_arn
admin_db_url_parameter_arn      = module.rds_staging.ssm_admin_db_url_parameter_arn
master_db_url_parameter_arn     = module.rds_staging.ssm_master_db_url_parameter_arn
admin_db_password_parameter_arn = module.rds_staging.ssm_admin_db_password_parameter_arn
app_db_password_parameter_arn   = module.rds_staging.ssm_app_db_password_parameter_arn
app_db_username                 = module.rds_staging.app_db_username
admin_db_username               = module.rds_staging.admin_db_username
```

Optionally delete the RDS module directory once no environments reference it:

```bash
rm -rf ops/infra/modules/rds/
```

**Add the replacement database resource** and update the ECS task definition environment
variables to reference the new connection details.

**Verify with `terraform plan`:**

```bash
cd ops/infra/environments/staging
terraform init -backend-config=backend.tfvars
terraform plan -var-file=staging.tfvars
```

Confirm the plan shows destruction of RDS resources and creation of the replacement. Apply
only after reviewing the plan output for unexpected changes.

---

## Step 6 — Switching to a different engine

After removing the `db` Docker service, add your replacement. Examples:

**MySQL:**

```yaml
# In ops/docker/compose.yaml:
db:
  image: mysql:8.4
  environment:
    MYSQL_DATABASE: ${MYSQL_DATABASE:-app}
    MYSQL_USER: ${MYSQL_USER:-app}
    MYSQL_PASSWORD: ${MYSQL_PASSWORD:-app}
    MYSQL_ROOT_PASSWORD: ${MYSQL_ROOT_PASSWORD:-root}
  volumes:
    - db_data:/var/lib/mysql
  networks:
    - app
  healthcheck:
    test: ['CMD', 'mysqladmin', 'ping', '-h', 'localhost']
    interval: 5s
    timeout: 5s
    retries: 5
```

**SQLite** (zero-infrastructure, development-only):

No Docker service needed. Set `DATABASE_URL=sqlite:///%kernel.project_dir%/var/app.db` and
ensure `var/` is writable inside the container.

---

## Verification

**1. Application starts without the `db` service:**

```bash
docker compose --env-file ops/docker/.env -f ops/docker/compose.yaml up -d
docker compose --env-file ops/docker/.env -f ops/docker/compose.yaml ps
```

All services should show `running` or `healthy`. The `db` and `pgadmin` services must not
appear.

**2. Health check and database-backed tests pass:**

```bash
make test-php-functional
```

**3. No PostgreSQL references remain:**

```bash
grep -r "postgres\|pgsql\|POSTGRES" . \
  --include="*.yaml" \
  --include="*.env*" \
  --include="*.php" \
  --include="*.tf" \
  --exclude-dir=".git" \
  --exclude-dir="vendor"
```

The command should return no output (except any intentional references in this documentation
folder). Any remaining matches in `src/`, `config/`, or `ops/` indicate files that still
reference PostgreSQL and must be updated.

---

## Step 7 — Mark related ADRs

PostgreSQL is the subject of two ADRs. Update them to reflect the change.

**If you removed PostgreSQL entirely (no replacement engine):**

- Open `docs/adr/010-postgresql-role-separation-rls.md`, change `**Status:** Accepted` to
  `**Status:** Deprecated`, and add a note that PostgreSQL was removed.
- Open `docs/adr/013-cache-backend.md`, change `**Status:** Accepted` to
  `**Status:** Deprecated`, and add a note that the PostgreSQL cache backend was removed.
- Update the `Status` column for ADR-010 and ADR-013 in `docs/adr/README.md`.

**If you replaced PostgreSQL with another engine:**

- Create a new ADR (e.g. `docs/adr/014-database-engine.md`) documenting the new engine
  decision and its rationale.
- Open `docs/adr/010-postgresql-role-separation-rls.md`, change `**Status:** Accepted` to
  `**Status:** Superseded`, and add a reference to the new ADR:
  > Superseded by ADR-014 (or whichever number you assigned).
- Open `docs/adr/013-cache-backend.md`, change `**Status:** Accepted` to
  `**Status:** Superseded`, and add the same reference.
- Update the `Status` column for ADR-010 and ADR-013 in `docs/adr/README.md` and add a row
  for the new ADR.
