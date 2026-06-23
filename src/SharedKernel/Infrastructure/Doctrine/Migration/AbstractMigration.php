<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration;

use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\ForbiddenSearchPathModification;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\InvalidColumnPrivilege;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\InvalidTablePrivilege;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\PolicyNameTooLong;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\SchemaQualifiedIdentifier;
use Doctrine\DBAL\Connection;
use Doctrine\Migrations\AbstractMigration as DoctrineMigration;
use Psr\Log\LoggerInterface;

/**
 * Base class for all Doctrine migrations in this project.
 *
 * Injects two runtime values — the app DB user and the current schema name —
 * so migration files stay free of environment-specific strings.
 *
 * Both values are set as env vars (DB_ROLE_APP, DB_SCHEMA) on the migration
 * ECS task at deploy time, injected here via App\SharedKernel\Infrastructure\Migration\MigrationFactory.
 *
 * Convention
 * ----------
 * Every migration that creates a table must call grantTableLevelPrivileges() in up():
 *
 *   public function up(Schema $schema): void
 *   {
 *       $this->addSql('CREATE TABLE article (id INT PRIMARY KEY, ...)');
 *       $this->grantTableLevelPrivileges('article', TablePrivilege::SELECT);
 *   }
 *
 *   public function down(Schema $schema): void
 *   {
 *       $this->revokeTableLevelPrivileges('article', TablePrivilege::SELECT);
 *       $this->addSql('DROP TABLE article');
 *   }
 *
 * Use schemaName() only when the migration genuinely needs an explicit schema
 * reference (cross-schema queries, information_schema lookups, DEFAULT PRIVILEGES).
 * For ordinary table operations, rely on search_path — it resolves unqualified
 * names to the correct schema automatically.
 */
abstract class AbstractMigration extends DoctrineMigration
{
    public function __construct(
        Connection $connection,
        LoggerInterface $logger,
        private readonly string $appUser,
        private readonly string $schema,
    ) {
        parent::__construct($connection, $logger);
    }

    /**
     * @param array<mixed> $params
     * @param array<mixed> $types
     */
    public function addSql(string $sql, array $params = [], array $types = []): void
    {
        if (1 === preg_match('/\bSET\s+search_path\b/i', $sql)) {
            throw ForbiddenSearchPathModification::forSql($sql);
        }

        // Matches: public.users, "public".users and "public"."users"
        // \b prevents false positives on identifiers like mypublic.something
        $schemaPattern = preg_quote($this->schema, '/');
        if (1 === preg_match('/(?:"'.$schemaPattern.'"|\b'.$schemaPattern.')\./', $sql)) {
            throw SchemaQualifiedIdentifier::forSql($sql, $this->schema);
        }

        parent::addSql($sql, $params, $types);
    }

    protected function enableRowLevelSecurity(string $table): void
    {
        $this->addSql(\sprintf('ALTER TABLE %s ENABLE ROW LEVEL SECURITY', $table));
    }

    protected function disableRowLevelSecurity(string $table): void
    {
        $this->addSql(\sprintf('ALTER TABLE %s DISABLE ROW LEVEL SECURITY', $table));
    }

    protected function createPolicy(
        string $table,
        string $policy,
        RlsPolicyType $type,
        RlsPolicyCommand $command,
        ?string $usingExpression = null,
        ?string $checkExpression = null,
    ): void {
        if (str_contains($table, '.')) {
            throw SchemaQualifiedIdentifier::forTable($table);
        }

        $policyName = 'app_user_'.$policy;

        if (\strlen($policyName) > 63) {
            throw PolicyNameTooLong::forPolicy($policyName);
        }

        $sql = \sprintf(
            'CREATE POLICY %s ON %s.%s AS %s FOR %s TO %s',
            $policyName,
            $this->schema,
            $table,
            $type->name,
            $command->name,
            $this->appUser,
        );

        if (null !== $usingExpression) {
            $sql .= \sprintf(' USING (%s)', $usingExpression);
        }

        if (null !== $checkExpression) {
            $sql .= \sprintf(' WITH CHECK (%s)', $checkExpression);
        }

        parent::addSql($sql);
    }

    protected function dropPolicy(string $table, string $policy): void
    {
        if (str_contains($table, '.')) {
            throw SchemaQualifiedIdentifier::forTable($table);
        }

        $policyName = 'app_user_'.$policy;

        if (\strlen($policyName) > 63) {
            throw PolicyNameTooLong::forPolicy($policyName);
        }

        parent::addSql(\sprintf('DROP POLICY IF EXISTS %s ON %s.%s', $policyName, $this->schema, $table));
    }

    /**
     * Grant column-level privileges on a table.
     *
     * Emits a single GRANT statement of the form:
     *   GRANT SELECT (id, name), UPDATE (name) ON <table> TO <appUser>
     *
     * Only SELECT, INSERT, and UPDATE are valid column-level privileges in PostgreSQL.
     *
     * @param array<string, list<ColumnPrivilege>> $columnPrivileges e.g. ['id' => [ColumnPrivilege::SELECT], 'name' => [ColumnPrivilege::SELECT, ColumnPrivilege::UPDATE]]
     */
    protected function grantColumnLevelPrivilegesOnTable(string $table, array $columnPrivileges): void
    {
        $clauses = $this->buildColumnLevelPrivilegesOnTable($columnPrivileges, $table);

        implode(', ', $clauses)
            |> (fn ($x) => \sprintf('GRANT %s ON %s TO %s', $x, $table, $this->appUser))
            |> $this->addSql(...);
    }

    /**
     * Revoke column-level privileges from the app user.
     *
     * Mirrors grantColumnLevelPrivilegesOnTable — same input shape, same validation.
     *
     * @param array<string, list<ColumnPrivilege>> $columnPrivileges e.g. ['id' => [ColumnPrivilege::SELECT], 'name' => [ColumnPrivilege::SELECT, ColumnPrivilege::UPDATE]]
     */
    protected function revokeColumnLevelPrivilegesOnTable(string $table, array $columnPrivileges): void
    {
        $clauses = $this->buildColumnLevelPrivilegesOnTable($columnPrivileges, $table);

        implode(', ', $clauses)
            |> (fn ($x) => \sprintf('REVOKE %s ON %s FROM %s', $x, $table, $this->appUser))
            |> $this->addSql(...);
    }

    /**
     * Grant the app user access to a table.
     *
     * The table name is unqualified — search_path resolves it to the correct
     * schema, so the same migration file works for every environment.
     *
     * Default privileges are SELECT, INSERT, UPDATE. Pass an explicit list to
     * restrict (e.g. ['SELECT'] for read-only) or expand (e.g. add 'DELETE'
     * for tables where soft-delete is not the pattern).
     *
     * Only SELECT, INSERT, UPDATE, and DELETE are permitted. TRUNCATE, REFERENCES,
     * and TRIGGER are valid PostgreSQL privileges but are not allowed for the app user.
     */
    protected function grantTableLevelPrivileges(string $table, TablePrivilege ...$privileges): void
    {
        foreach ($privileges as $privilege) {
            if (!$privilege->isAllowed()) {
                throw InvalidTablePrivilege::forDisallowedPrivilege($table, $privilege);
            }
        }

        $list = array_map(static fn (TablePrivilege $privilege) => $privilege->name, $privileges)
            |> (static fn ($names) => implode(', ', $names));

        $this->addSql("GRANT {$list} ON {$table} TO {$this->appUser}");
    }

    /**
     * Revoke table-level privileges from the app user.
     *
     * Applies the same privilege validation as grantTableLevelPrivileges to catch
     * developer mistakes early. The default matches the grant default so a symmetric
     * revoke call requires no extra arguments.
     */
    protected function revokeTableLevelPrivileges(string $table, TablePrivilege ...$privileges): void
    {
        foreach ($privileges as $privilege) {
            if (!$privilege->isAllowed()) {
                throw InvalidTablePrivilege::forDisallowedPrivilege($table, $privilege);
            }
        }

        $list = array_map(static fn (TablePrivilege $privilege) => $privilege->name, $privileges)
                |> (static fn ($names) => implode(', ', $names));

        $this->addSql("REVOKE {$list} ON {$table} FROM {$this->appUser}");
    }

    /**
     * Grant the app user the USAGE privilege on the sequence backing a serial/identity column.
     *
     * USAGE is the only privilege Doctrine needs: it calls nextval() internally before
     * every INSERT to obtain the next ID and stores the result in memory — it never
     * calls currval() (SELECT) or setval() (UPDATE). Granting only USAGE follows the
     * principle of least privilege: the app user can advance the sequence but cannot
     * inspect or reset it.
     *
     * pg_get_serial_sequence() resolves the actual sequence name at runtime, so the
     * grant stays correct even when the name deviates from the default pattern.
     * A `DO` block is required because PostgreSQL's GRANT … ON SEQUENCE does not accept
     * a function call as the sequence name — the name must be a literal identifier.
     */
    protected function grantSequencePrivileges(string $table, string $column): void
    {
        $this->addSql(\sprintf(
            <<<'SQL'
            DO $$
            BEGIN
                EXECUTE format(
                    'GRANT USAGE ON SEQUENCE %%s TO %s',
                    pg_get_serial_sequence('%s', '%s')
                );
            END
            $$
            SQL,
            $this->appUser,
            $table,
            $column,
        ));
    }

    /**
     * Revoke the USAGE privilege on the sequence backing a serial/identity column from the app user.
     *
     * Uses the same pg_get_serial_sequence() DO-block approach as grantSequencePrivileges
     * to resolve the sequence name at runtime.
     */
    protected function revokeSequencePrivileges(string $table, string $column): void
    {
        $this->addSql(\sprintf(
            <<<'SQL'
            DO $$
            BEGIN
                EXECUTE format(
                    'REVOKE USAGE ON SEQUENCE %%s FROM %s',
                    pg_get_serial_sequence('%s', '%s')
                );
            END
            $$
            SQL,
            $this->appUser,
            $table,
            $column,
        ));
    }

    /**
     * Grant the app user the EXECUTE privilege on a function or procedure.
     *
     * Pass the function name with its argument-type signature when overloaded
     * functions exist (e.g. 'calculate_total(integer, integer)'). For unambiguous
     * functions, the bare name is sufficient.
     *
     * EXECUTE is the only meaningful privilege on a function; no privilege list
     * is needed.
     */
    protected function grantFunctionPrivileges(string $function): void
    {
        $this->addSql("GRANT EXECUTE ON FUNCTION {$function} TO {$this->appUser}");
    }

    /**
     * Revoke the EXECUTE privilege on a function or procedure from the app user.
     */
    protected function revokeFunctionPrivileges(string $function): void
    {
        $this->addSql("REVOKE EXECUTE ON FUNCTION {$function} FROM {$this->appUser}");
    }

    /**
     * @param array<string, list<ColumnPrivilege>> $columnPrivileges e.g. ['id' => [ColumnPrivilege::SELECT], 'name' => [ColumnPrivilege::SELECT, ColumnPrivilege::UPDATE]]
     *
     * @return list<string>
     */
    private function buildColumnLevelPrivilegesOnTable(array $columnPrivileges, string $table): array
    {
        $byPrivilege = [];
        foreach ($columnPrivileges as $column => $privileges) {
            foreach ($privileges as $privilege) {
                if (!$privilege instanceof ColumnPrivilege) {
                    throw InvalidColumnPrivilege::forPrivilege($table, $column, $privilege);
                }
                $byPrivilege[$privilege->name][] = $column;
            }
        }

        $clauses = [];
        foreach ($byPrivilege as $privilege => $columns) {
            $clauses[] = \sprintf('%s (%s)', $privilege, implode(', ', $columns));
        }

        return $clauses;
    }
}
