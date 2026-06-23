# Teardown Guides

Pick the guides you need, follow them, then delete this entire `docs/teardown/` folder once
the project is shaped for your team.

---

## Guide index

| File                                                             | Removes                                                                | When to use                                                                |
| ---------------------------------------------------------------- | ---------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| [remove-user-scaffold.md](remove-user-scaffold.md)               | `src/User/`, JWT auth, User migrations, Deptrac layers                 | Once your own domain follows the same DDD/CQRS/Event-Sourcing patterns     |
| [remove-postgresql.md](remove-postgresql.md)                     | PostgreSQL Docker service, PgAdmin, DB env vars, RDS Terraform modules | Switching to MySQL, SQLite, or another engine                              |
| [remove-traefik.md](remove-traefik.md)                           | Traefik labels and network from Docker Compose                         | Switching to Caddy standalone TLS or direct port exposure                  |
| [remove-preview-environments.md](remove-preview-environments.md) | Per-PR preview ECS environments and shared RDS                         | Keeping staging/prod but dropping per-PR environments                      |
| [remove-terraform-aws.md](remove-terraform-aws.md)               | All AWS infrastructure, deployment workflows, GitHub environments      | Replacing AWS with another cloud or removing cloud infrastructure entirely |

---

## Small removals (no separate guide needed)

### Sentry

```bash
composer remove sentry/sentry-symfony
rm config/packages/sentry.yaml
```

**ADR-012 (`docs/adr/012-observability.md`)** covers the full observability stack including
Sentry. If Sentry is the only thing being removed (structured logging and PII scrubbing from
that ADR still apply), do **not** change the ADR status — instead, update the ADR body to
note that Sentry is no longer used. Only mark ADR-012 `Deprecated` or `Superseded` if the
entire observability stack described in it is being replaced.

In `config/bundles.php`, remove:

```php
Sentry\SentryBundle\SentryBundle::class => ['all' => true],
```

### PgAdmin

Edit `ops/docker/compose.yaml`: remove the `pgadmin` service block and the `pgadmin_data`
volume declaration. Delete the PgAdmin configuration directory:

```bash
rm -rf ops/docker/pgadmin/
```

### API docs (`/doc` endpoint)

```bash
composer remove nelmio/api-doc-bundle zircote/swagger-php \
  phpdocumentor/reflection-docblock phpstan/phpdoc-parser
rm config/packages/nelmio_api_doc.yaml
rm config/routes/nelmio_api_doc.yaml
```

In `config/bundles.php`, remove:

```php
Nelmio\ApiDocBundle\NelmioApiDocBundle::class => ['all' => true],
```

In `dev-tools/deptrac.yaml`, remove the `Vendor_ApiDoc` layer definition and its
`ruleset` entry.

In `config/packages/security.yaml`, remove the public-access rule for `/doc`:

```yaml
# DELETE:
- { path: ^/doc, roles: PUBLIC_ACCESS }
```
