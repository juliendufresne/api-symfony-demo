# Failed Database Migration

## Symptom

The `deploy-*.yml` workflow fails at the **Run database migrations** step. The
summary or logs show:

```
Migration exit code: 1
Migration failed — aborting deploy, existing tasks keep serving traffic
```

The ECS service update step is skipped. The previous image and schema version
remain in production.

## Cause

A migration file contains invalid SQL, references a table or column that does
not exist in the current schema, or conflicts with an existing index or
constraint.

## Resolution

**1. Read the migration task logs.**

Find the task ARN from the failed workflow step output (look for "Waiting for
migration task arn:aws:ecs:..."). Then fetch the logs:

```bash
aws logs get-log-events \
  --log-group-name "/ecs/<project>-<env>" \
  --log-stream-name "migrate/<task-id>" \
  --query 'events[*].message' \
  --output text
```

The Doctrine error message will identify the failing SQL statement.

**2. Fix the migration file.**

Edit the migration in `migrations/`. Common fixes:

- Add `IF NOT EXISTS` / `IF EXISTS` guards for idempotency
- Correct a type mismatch or constraint violation
- Add a missing `down()` companion for the failing `up()` statement

**3. Test locally before pushing.**

```bash
# Roll back to before the failing version
php bin/console doctrine:migrations:execute --down 'DoctrineMigrations\Version...'

# Re-apply with the fix
php bin/console doctrine:migrations:execute --up 'DoctrineMigrations\Version...'
```

**4. Push the fix.**

```bash
git add migrations/
git commit -m "fix(migrations): correct <description>"
git push
```

CI will re-run the full deploy sequence. The failed migration version will be
re-attempted.
