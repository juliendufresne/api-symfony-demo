# Removing the User Scaffold

## Why this bounded context exists

The `User` bounded context is a proof of concept demonstrating the full DDD / CQRS /
Event-Sourcing stack in one place: an aggregate with an event store (`user_events`), a
projection rebuilt from events (`user_projections`), a read-model DTO returned by query
handlers, and hexagonal architecture layer isolation enforced by Deptrac. It also wires the
JWT auth flow end-to-end and provides test patterns at every layer (unit, integration,
functional).

It is the canonical reference pattern for new bounded contexts. Remove it once your own domain
follows the same patterns and you no longer need the reference implementation.

---

## Before you start

Confirm none of your new domain code imports anything from `App\User\`:

```bash
grep -r 'App\\User\\' src/ --include='*.php' -l
```

The only results should be files inside `src/User/` itself. If other contexts import `User`
types, resolve those dependencies first.

---

## Step 1 — Delete PHP source

```bash
rm -rf src/User/
```

This removes:

- `src/User/Domain/` — aggregate root, value objects, domain events, repository interfaces
- `src/User/Application/` — command/query handlers, projections, `UserResponse` read-model DTO
- `src/User/Infrastructure/` — Doctrine event repositories, projection repository, security
  adapters (`UserProjectionProvider`, `UserPasswordHasher`), fixtures
- `src/User/Presentation/` — `RegisterUserController`, `GetUserController`, `AuthController`,
  `ListUsersController`

---

## Step 2 — Delete tests

```bash
rm -rf tests/Unit/User/ tests/Functional/User/ tests/Integration/User/
```

`AuthenticatedWebTestCase.php` lives inside `tests/Functional/User/` and is deleted here.
If you have functional tests in other contexts that extend it, move the base class to a
shared location before running this command.

---

## Step 3 — Remove service wiring

Delete the entire `config/services/user.yaml` file — it is User-only:

```bash
rm config/services/user.yaml
```

In `config/services.yaml`, remove the import line:

```yaml
# DELETE this line:
- { resource: 'services/user.yaml' }
```

---

## Step 4 — Update `config/packages/security.yaml`

Replace the entire file with a minimal stateless firewall. There is no provider, no password
hasher, and no JWT — add those back when your own domain has an auth layer:

```yaml
security:
  firewalls:
    dev:
      pattern: ^/(_(profiler|wdt)|assets|build)/
      security: false
    main:
      stateless: true

  access_control: []
```

Also delete the logout route loader — it is no longer relevant:

```bash
rm config/routes/security.yaml
```

---

## Step 5 — Delete JWT config

```bash
rm -rf config/jwt/
rm config/packages/lexik_jwt_authentication.yaml
```

Also delete the JWT keys runbook — it describes keypair management that no longer applies:

```bash
rm docs/runbooks/jwt-keys.md
```

---

## Step 6 — Remove User migrations

The User bounded context created one migration. `Version19700101000001`

```bash
rm migrations/Version19700101000001.php   # user_events. user_projections and email_events tables
```

Optionally, delete the `email_type` type from `Version19700101000000`.  
This type is used to ensure the same datatype is used for emails cross-context.

```bash
rm migrations/Version19700101000000.php
```

> [!NOTE]<br>You will need to remove the database volume and rebuild it to start fresh
> `make down; docker volume --prune --force; make install`

---

## Step 7 — Update `dev-tools/deptrac.yaml`

Delete all 7 User layer definitions from the `layers:` section:

- `User_Domain`
- `User_Application_Command`
- `User_Application_EventProjection`
- `User_Application_Query`
- `User_Application_Port`
- `User_Infrastructure`
- `User_Presentation`

Delete the corresponding `ruleset:` entries for each of those layers.

---

## Step 8 — Remove `.env` JWT variables

Delete the `lexik/jwt-authentication-bundle` block from `.env`:

```bash
###> lexik/jwt-authentication-bundle ###
JWT_SECRET_KEY=%kernel.project_dir%/config/jwt/private.pem
JWT_PUBLIC_KEY=%kernel.project_dir%/config/jwt/public.pem
JWT_PASSPHRASE=...
###< lexik/jwt-authentication-bundle ###
```

---

## Step 9 — Remove Makefile targets

Remove the following targets from `Makefile`:

- `jwt-keys` (the `.PHONY` target and its recipe)
- The `config/jwt/private.pem config/jwt/public.pem &:` target and its RSA keypair recipe
- `jwt-token` and its recipe

---

## Step 10 — Optional package removal

Remove packages that are no longer needed. For each, also remove the corresponding
`::class` line from `config/bundles.php`.

```bash
composer remove lexik/jwt-authentication-bundle
composer remove symfony/security-bundle        # also removes symfony/password-hasher transitively
composer remove symfony/validator              # only if no other validation remains
composer remove symfony/rate-limiter           # only if config/packages/rate_limiter.yaml is deleted
```

> `symfony/password-hasher` is a transitive dependency of `symfony/security-bundle` — removing
> `security-bundle` is sufficient; there is no separate `composer remove` step for it.

---

## Step 11 — Mark related ADRs

The User bounded context is the decision context behind two ADRs. Update them to reflect
the removal.

**`docs/adr/007-event-sourcing.md`** — Change `**Status:** Accepted` to
`**Status:** Deprecated` and add a note below the status line:

> Deprecated: the User bounded context (the only consumer of this event-sourcing stack) was
> removed. If a new context adopts event sourcing, open a fresh ADR for that context.

**`docs/adr/006-authentication.md`** — Change `**Status:** Accepted` to
`**Status:** Deprecated` and add a note below the status line:

> Deprecated: JWT RS256 authentication was removed together with the User scaffold. Re-open
> a new ADR when an auth layer is added for your own domain.

**`docs/adr/README.md`** — Update the `Status` column for ADR-006 and ADR-007 from
`Accepted` to `Deprecated`.

---

## Verification

```bash
bin/console debug:router                                             # no /v1/users or /v1/auth routes
bin/console debug:container --tag=messenger.message_handler         # no User handlers
make lint                                                            # Deptrac, PHPStan, CS all pass
make test                                                            # full suite green
```
