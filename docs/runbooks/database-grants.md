# Auditing Database Grants

## Symptom

One of the following:

- An HTTP request fails with `ERROR: permission denied for table <name>` in the
  application logs
- A table was created by a migration but the app user was not granted access
  (the `grantTableLevelPrivileges()` call was accidentally omitted)
- A security review requires a full list of what the app user can access

## Cause

Table-level grants live inside migration files. If a migration creates a table
without calling `grantTableLevelPrivileges()`, the table exists but the app user
cannot read or write it.

## Resolution

**Run the audit script** against the target environment:

```bash
# Production
ops/infra/scripts/db-show-grants.sh production

# Staging
ops/infra/scripts/db-show-grants.sh staging

# Preview shared RDS
ops/infra/scripts/db-show-grants.sh preview
```

The script reads `ADMIN_DATABASE_URL` from SSM and queries
`information_schema.role_table_grants` for the app user. It prints a table of
`(table_name, privileges)` rows — one row per table that has any grant.

**If a table is missing from the output**, the `grantTableLevelPrivileges()` call
was omitted from the migration that created it. Fix by writing a new migration:

```php
public function up(Schema $schema): void
{
    // Re-issue the missing grants
    $this->grantTableLevelPrivileges('missing_table', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE, TablePrivilege::DELETE);
}

public function down(Schema $schema): void
{
    // Nothing — removing the grant would break the app
}
```

Merge the fix migration through the normal deploy sequence.
