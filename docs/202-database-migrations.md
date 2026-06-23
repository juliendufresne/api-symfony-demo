# 105 — Database Migrations

This guide covers everything a developer needs to write, run, and test database
migrations. The project uses Doctrine Migrations with a custom base class that
injects environment-specific values so migration files stay free of hardcoded
schema names and role names.

## How migrations fit in the architecture

Migrations live in `migrations/` at the project root. They belong to the
`DoctrineMigrations` namespace (Doctrine convention) but extend
`App\SharedKernel\Infrastructure\Doctrine\Migration\AbstractMigration`, not
Doctrine's own base class.

The infrastructure layer in
`src/SharedKernel/Infrastructure/Doctrine/Migration/` provides:

| Class               | Role                                                          |
| ------------------- | ------------------------------------------------------------- |
| `AbstractMigration` | Base class — injects `DB_ROLE_APP` and `DB_SCHEMA` at runtime |
| `MigrationFactory`  | Doctrine extension point — wires the constructor injections   |

You never instantiate these classes directly. Doctrine calls `MigrationFactory`
when it runs a migration, which injects `appUser` and `schemaName` into every
migration instance.

## Creating a migration

```bash
php bin/console doctrine:migrations:generate
```

This creates a timestamped file in `migrations/` with an empty `up()` and
`down()` method. Open the file and extend the project base class:

```php
<?php

declare(strict_types=1);

namespace DoctrineMigrations;

use App\SharedKernel\Infrastructure\Doctrine\Migration\AbstractMigration;
use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;
use Doctrine\DBAL\Schema\Schema;

final class Version20240115120000 extends AbstractMigration
{
    public function up(Schema $schema): void
    {
        $this->addSql('CREATE TABLE article (id UUID PRIMARY KEY, title VARCHAR(255) NOT NULL)');
        $this->grantTableLevelPrivileges('article', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE);
    }

    public function down(Schema $schema): void
    {
        $this->revokeTableLevelPrivileges('article', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE);
        $this->addSql('DROP TABLE article');
    }
}
```

The generated file will extend Doctrine's own base class. **Change the `extends`
line** to `AbstractMigration` from the project.

## Forbidden commands

**Never run `doctrine:schema:update --force` in any environment.**

This command reads the current Doctrine mapping and issues DDL to make the
database match. It has no concept of a migration history — it can silently drop
columns, rename tables, or delete data that Doctrine can no longer see in the
mapping.

| Command                             | Status                       | Reason                                           |
| ----------------------------------- | ---------------------------- | ------------------------------------------------ |
| `doctrine:schema:update --force`    | ❌ Forbidden everywhere      | Destructive; bypasses migration history          |
| `doctrine:schema:update --dump-sql` | ⚠️ Local debug only          | Safe to read, never safe to execute manually     |
| `doctrine:schema:drop --force`      | ❌ Forbidden in staging/prod | Destroys the entire schema; local dev reset only |
| `doctrine:schema:create`            | ❌ Forbidden in staging/prod | Creates tables outside migration tracking        |
| `doctrine:migrations:migrate`       | ✅ Only safe migration path  | Always use this                                  |

The app user (`app_<env>`) has no DDL privileges (`CREATE`, `ALTER`, `DROP`) in
staging and production, which means `doctrine:schema:update --force` would fail
at the database level anyway. Do not rely on this as a safety net — the command
must not run locally either, since it would corrupt your local migration
history.

If you need to inspect what Doctrine _would_ generate, use
`doctrine:schema:update --dump-sql` to read the output without applying it.

---

## Rules for migration files

**Never hardcode environment-specific values.** The same migration runs in
development, preview, staging, and production. Schema name and role name differ
across environments and are injected at runtime.

| Do not write                             | Write instead                                                         |
| ---------------------------------------- | --------------------------------------------------------------------- |
| `GRANT SELECT ON article TO app_preview` | `$this->grantTableLevelPrivileges('article', TablePrivilege::SELECT)` |
| `IN SCHEMA public`                       | `IN SCHEMA {$this->schemaName()}`                                     |
| `SET search_path = public`               | (never needed — search_path is set by DATABASE_URL)                   |

**Use unqualified table names in SQL.** The `search_path` is already set in
`DATABASE_URL` to the correct schema for the current environment.
`CREATE TABLE article` creates in the right schema automatically.

**Call `grantTableLevelPrivileges()` for every table you create.** Without the
grant the app user cannot `SELECT` or `INSERT` into the new table and every HTTP
request that hits that table will fail.

**Revoke before dropping in `down()`.** Explicitly revoke grants before
`DROP TABLE`.

## `grantTableLevelPrivileges()` reference

```php
use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;

// Standard read-write table
$this->grantTableLevelPrivileges('article', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE);

// Read-only table — the app must never write to it
$this->grantTableLevelPrivileges('audit_log', TablePrivilege::SELECT);

// Table where DELETE is intentional
$this->grantTableLevelPrivileges('session', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE, TablePrivilege::DELETE);
```

Only `SELECT`, `INSERT`, `UPDATE`, and `DELETE` are permitted for the app user.
`TRUNCATE`, `REFERENCES`, and `TRIGGER` are not allowed.

## `schemaName()` reference

Use `schemaName()` in the rare cases where a migration needs an explicit schema
reference — for example, a cross-schema query or an `information_schema` lookup:

```php
$schema = $this->schemaName();

// Example: set default privileges for future tables in this schema
$this->addSql(
    "ALTER DEFAULT PRIVILEGES FOR ROLE {$this->appUser}
       IN SCHEMA {$schema}
     GRANT SELECT ON TABLES TO {$this->appUser}"
);
```

In the vast majority of migrations you will not need `schemaName()` at all.
Reserve it for SQL that cannot rely on `search_path`.

## Row-level security helpers

For tables that require row-level security (RLS), use the dedicated helpers
rather than hand-writing `ALTER TABLE` and `CREATE POLICY` statements:

```php
// Enable RLS on a table
$this->enableRowLevelSecurity('article');

// Create a policy
$this->createPolicy(
    'article',
    'select_own',
    RlsPolicyType::PERMISSIVE,
    RlsPolicyCommand::SELECT,
    usingExpression: 'user_id = current_user',
);
```

## Column-level privilege helpers

For fine-grained column access:

```php
use App\SharedKernel\Infrastructure\Doctrine\Migration\ColumnPrivilege;

$this->grantColumnLevelPrivilegesOnTable('article', [
    'id'    => [ColumnPrivilege::SELECT],
    'title' => [ColumnPrivilege::SELECT, ColumnPrivilege::UPDATE],
]);
```

## Sequence privilege helpers

For serial or identity columns, grant USAGE on the backing sequence:

```php
$this->grantSequencePrivileges('article', 'id');
```

## Function privilege helpers

To grant EXECUTE on a PostgreSQL function or procedure:

```php
$this->grantFunctionPrivileges('calculate_total(integer, integer)');
```

## Running migrations locally

The preferred way to run migrations locally is via `make db-migrate`, which
runs Doctrine migrations inside the app container using the admin connection:

```bash
make db-migrate
```

To target the test database instead:

```bash
make db-migrate php_env=test
```

You can also invoke Doctrine's console commands directly inside the app
container:

```bash
php bin/console doctrine:migrations:migrate --no-interaction
```

To see the migration status (which versions are pending):

```bash
php bin/console doctrine:migrations:status
```

To run a single migration version:

```bash
php bin/console doctrine:migrations:execute --up 'DoctrineMigrations\Version20240115120000'
```

To roll back a single version:

```bash
php bin/console doctrine:migrations:execute --down 'DoctrineMigrations\Version20240115120000'
```

## Testing migrations

Every migration should be tested up and down before merging:

```bash
# Apply
php bin/console doctrine:migrations:execute --up 'DoctrineMigrations\Version...'

# Verify the schema looks correct
php bin/console doctrine:query:sql "SELECT column_name FROM information_schema.columns WHERE table_name = 'article'"

# Roll back
php bin/console doctrine:migrations:execute --down 'DoctrineMigrations\Version...'

# Verify the table is gone
php bin/console doctrine:query:sql "SELECT to_regclass('article')"
```

If `down()` is not safe (e.g., it drops a column that would destroy data), leave
it empty and add a comment explaining why.

## Development fixtures

Fixtures populate a local database with a known, reproducible dataset. They are
loaded via `make db-fixtures`, which purges the database and reloads all
fixtures from scratch. Running it multiple times always produces the same state.

### Rules for fixture files

**Use fixed UUIDs, never generated ones.** Every fixture class exposes its IDs
as public constants so tests can reference them without hard-coding strings:

```php
final class UserFixture extends Fixture
{
    public const string UUID_ALICE = '00000000-0000-7000-8000-000000000001';
    public const string UUID_BOB   = '00000000-0000-7000-8000-000000000002';
    // ...
}
```

```php
// In a test:
$user = $repository->findById(new UserId(UserFixture::UUID_ALICE));
```

**Use fixed timestamps.** Date values must be hardcoded ISO 8601 strings, never
`new \DateTimeImmutable()` (which varies by run):

```php
// Correct
new \DateTimeImmutable('2026-01-01T00:00:00+00:00')

// Wrong — non-deterministic
new \DateTimeImmutable()
```

**Use realistic but obviously fake data.** Emails like `alice@example.com`,
names like `Alice Example`. Never real personal data.

**Fixtures live in `Infrastructure/Doctrine/Fixture/`** inside their bounded context:

```
src/User/Infrastructure/Doctrine/Fixture/UserFixture.php
```

## Cross-references

- `303-database-migrations.md` — infrastructure view: credential tiers, SSM
  parameters, ECS task definitions, and the preview shared RDS
- `runbooks/` — remediation for
  [failed migrations](runbooks/database-migration-failure.md) and
  [running the migrate task manually](runbooks/bootstrap-and-migrations.md)
- `src/SharedKernel/Infrastructure/Doctrine/Migration/AbstractMigration.php` — base class
  source
