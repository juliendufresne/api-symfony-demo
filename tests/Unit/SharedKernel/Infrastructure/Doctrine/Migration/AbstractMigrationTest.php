<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Doctrine\Migration;

use App\SharedKernel\Infrastructure\Doctrine\Migration\AbstractMigration;
use App\SharedKernel\Infrastructure\Doctrine\Migration\ColumnPrivilege;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\ForbiddenSearchPathModification;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\InvalidColumnPrivilege;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\InvalidTablePrivilege;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\PolicyNameTooLong;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\SchemaQualifiedIdentifier;
use App\SharedKernel\Infrastructure\Doctrine\Migration\RlsPolicyCommand;
use App\SharedKernel\Infrastructure\Doctrine\Migration\RlsPolicyType;
use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;
use Doctrine\DBAL\Connection;
use Doctrine\DBAL\Platforms\AbstractPlatform;
use Doctrine\DBAL\Schema\AbstractSchemaManager;
use Doctrine\DBAL\Schema\Schema;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Psr\Log\LoggerInterface;

final class AbstractMigrationTest extends TestCase
{
    private Connection $connection;
    private LoggerInterface $logger;

    protected function setUp(): void
    {
        $this->connection = self::createMock(Connection::class);
        $this->connection->expects(self::once())->method('createSchemaManager')
            ->willReturn(self::createStub(AbstractSchemaManager::class));
        $this->connection->expects(self::once())->method('getDatabasePlatform')
            ->willReturn(self::createStub(AbstractPlatform::class));

        $this->logger = self::createStub(LoggerInterface::class);
    }

    private function makeMigration(string $appUser, string $schema = 'public'): AbstractMigration&GrantProxy
    {
        return new class($this->connection, $this->logger, $appUser, $schema) extends AbstractMigration implements GrantProxy {
            public function up(Schema $schema): void
            {
            }

            public function callEnableRowLevelSecurity(string $table): void
            {
                $this->enableRowLevelSecurity($table);
            }

            public function callDisableRowLevelSecurity(string $table): void
            {
                $this->disableRowLevelSecurity($table);
            }

            public function callCreatePolicy(
                string $table,
                string $policy,
                RlsPolicyType $type,
                RlsPolicyCommand $command,
                ?string $usingExpression = null,
                ?string $checkExpression = null,
            ): void {
                $this->createPolicy($table, $policy, $type, $command, $usingExpression, $checkExpression);
            }

            public function callDropPolicy(string $table, string $policy): void
            {
                $this->dropPolicy($table, $policy);
            }

            public function callGrantColumnLevelPrivilegesOnTable(string $table, array $columnPrivileges): void
            {
                $this->grantColumnLevelPrivilegesOnTable($table, $columnPrivileges);
            }

            public function callRevokeColumnLevelPrivilegesOnTable(string $table, array $columnPrivileges): void
            {
                $this->revokeColumnLevelPrivilegesOnTable($table, $columnPrivileges);
            }

            public function callGrantTableLevelPrivileges(string $table, TablePrivilege ...$privileges): void
            {
                $this->grantTableLevelPrivileges($table, ...$privileges);
            }

            public function callRevokeTableLevelPrivileges(string $table, TablePrivilege ...$privileges): void
            {
                $this->revokeTableLevelPrivileges($table, ...$privileges);
            }

            public function callGrantSequencePrivileges(string $table, string $column): void
            {
                $this->grantSequencePrivileges($table, $column);
            }

            public function callRevokeSequencePrivileges(string $table, string $column): void
            {
                $this->revokeSequencePrivileges($table, $column);
            }

            public function callGrantFunctionPrivileges(string $function): void
            {
                $this->grantFunctionPrivileges($function);
            }

            public function callRevokeFunctionPrivileges(string $function): void
            {
                $this->revokeFunctionPrivileges($function);
            }
        };
    }

    // -------------------------------------------------------------------------
    // addSql — SET search_path
    // -------------------------------------------------------------------------

    #[Test]
    public function itThrowsOnSetSearchPathLowercase(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(ForbiddenSearchPathModification::class);

        $migration->addSql('set search_path to public');
    }

    #[Test]
    public function itThrowsOnSetSearchPathUppercase(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(ForbiddenSearchPathModification::class);

        $migration->addSql('SET SEARCH_PATH TO "preview_1"');
    }

    #[Test]
    public function itThrowsOnSetSearchPathMixedCase(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(ForbiddenSearchPathModification::class);

        $migration->addSql('Set Search_Path TO public');
    }

    #[Test]
    public function itDoesNotThrowOnNormalSql(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->addSql('CREATE TABLE users (id INT PRIMARY KEY)');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['CREATE TABLE users (id INT PRIMARY KEY)'], $statements);
    }

    // -------------------------------------------------------------------------
    // addSql — schema-qualified identifiers
    // -------------------------------------------------------------------------

    #[Test]
    public function itThrowsOnUnquotedSchemaQualifier(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(SchemaQualifiedIdentifier::class);

        $migration->addSql('CREATE TABLE public.users (id INT)');
    }

    #[Test]
    public function itThrowsOnDoubleQuotedSchemaUnquotedTable(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(SchemaQualifiedIdentifier::class);

        $migration->addSql('SELECT * FROM "public".users');
    }

    #[Test]
    public function itThrowsOnDoubleQuotedSchemaAndTable(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(SchemaQualifiedIdentifier::class);

        $migration->addSql('SELECT * FROM "public"."users"');
    }

    #[Test]
    public function itThrowsOnNonDefaultSchemaQualifier(): void
    {
        $migration = $this->makeMigration('app_user', 'preview_1');

        $this->expectException(SchemaQualifiedIdentifier::class);

        $migration->addSql('SELECT * FROM preview_1.users');
    }

    #[Test]
    public function itThrowsOnSchemaWithSpecialCharacters(): void
    {
        $migration = $this->makeMigration('app_user', 'previ$w_1');

        $this->expectException(SchemaQualifiedIdentifier::class);

        $migration->addSql('SELECT * FROM previ$w_1.users');
    }

    #[Test]
    public function itDoesNotThrowWhenSchemaNameAppearsWithoutDot(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->addSql('SELECT public_id FROM users');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['SELECT public_id FROM users'], $statements);
    }

    #[Test]
    public function itDoesNotThrowWhenDifferentSchemaIsUsed(): void
    {
        $migration = $this->makeMigration('app_user', 'preview_1');
        $migration->addSql('SELECT * FROM public.users');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['SELECT * FROM public.users'], $statements);
    }

    #[Test]
    public function itDoesNotThrowWhenSchemaNameIsSubstringOfIdentifier(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->addSql('SELECT * FROM mypublic.users');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['SELECT * FROM mypublic.users'], $statements);
    }

    // -------------------------------------------------------------------------
    // enableRowLevelSecurity / disableRowLevelSecurity
    // -------------------------------------------------------------------------

    #[Test]
    public function itEnablesRowLevelSecurity(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callEnableRowLevelSecurity('users');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['ALTER TABLE users ENABLE ROW LEVEL SECURITY'], $statements);
    }

    #[Test]
    public function itDisablesRowLevelSecurity(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callDisableRowLevelSecurity('users');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['ALTER TABLE users DISABLE ROW LEVEL SECURITY'], $statements);
    }

    // -------------------------------------------------------------------------
    // createPolicy
    // -------------------------------------------------------------------------

    #[Test]
    public function itCreatesPolicyWithNoExpressions(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callCreatePolicy('users', 'read', RlsPolicyType::RESTRICTIVE, RlsPolicyCommand::SELECT);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            ['CREATE POLICY app_user_read ON public.users AS RESTRICTIVE FOR SELECT TO app_user'],
            $statements,
        );
    }

    #[Test]
    public function itCreatesPolicyWithPermissiveType(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callCreatePolicy('users', 'read', RlsPolicyType::PERMISSIVE, RlsPolicyCommand::SELECT);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            ['CREATE POLICY app_user_read ON public.users AS PERMISSIVE FOR SELECT TO app_user'],
            $statements,
        );
    }

    #[Test]
    public function itCreatesPolicyWithUsingExpressionOnly(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callCreatePolicy('users', 'read', RlsPolicyType::RESTRICTIVE, RlsPolicyCommand::SELECT, 'tenant_id = current_setting(\'app.tenant_id\')::uuid');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            ["CREATE POLICY app_user_read ON public.users AS RESTRICTIVE FOR SELECT TO app_user USING (tenant_id = current_setting('app.tenant_id')::uuid)"],
            $statements,
        );
    }

    #[Test]
    public function itCreatesPolicyWithCheckExpressionOnly(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callCreatePolicy('users', 'insert', RlsPolicyType::RESTRICTIVE, RlsPolicyCommand::INSERT, null, 'tenant_id = current_setting(\'app.tenant_id\')::uuid');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            ["CREATE POLICY app_user_insert ON public.users AS RESTRICTIVE FOR INSERT TO app_user WITH CHECK (tenant_id = current_setting('app.tenant_id')::uuid)"],
            $statements,
        );
    }

    #[Test]
    public function itCreatesPolicyWithBothExpressions(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callCreatePolicy('users', 'update', RlsPolicyType::RESTRICTIVE, RlsPolicyCommand::UPDATE, 'tenant_id = current_setting(\'app.tenant_id\')::uuid', 'tenant_id = current_setting(\'app.tenant_id\')::uuid');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            ["CREATE POLICY app_user_update ON public.users AS RESTRICTIVE FOR UPDATE TO app_user USING (tenant_id = current_setting('app.tenant_id')::uuid) WITH CHECK (tenant_id = current_setting('app.tenant_id')::uuid)"],
            $statements,
        );
    }

    #[Test]
    public function itCreatePolicyWithNameOf63Bytes(): void
    {
        $migration      = $this->makeMigration('app_role');
        $longPolicyName = str_repeat('a', 63 - \strlen('app_user_'));

        $migration->callCreatePolicy('users', $longPolicyName, RlsPolicyType::RESTRICTIVE, RlsPolicyCommand::SELECT);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            ["CREATE POLICY app_user_{$longPolicyName} ON public.users AS RESTRICTIVE FOR SELECT TO app_role"],
            $statements,
        );
    }

    #[Test]
    public function itThrowsWhenCreatePolicyReceivesSchemaQualifiedTable(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(SchemaQualifiedIdentifier::class);

        $migration->callCreatePolicy('public.users', 'read', RlsPolicyType::RESTRICTIVE, RlsPolicyCommand::SELECT);
    }

    #[Test]
    public function itThrowsWhenCreatePolicyNameExceeds63Bytes(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(PolicyNameTooLong::class);

        $migration->callCreatePolicy('users', str_repeat('a', 60), RlsPolicyType::RESTRICTIVE, RlsPolicyCommand::SELECT);
    }

    // -------------------------------------------------------------------------
    // dropPolicy
    // -------------------------------------------------------------------------

    #[Test]
    public function itDropsPolicy(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callDropPolicy('users', 'read');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['DROP POLICY IF EXISTS app_user_read ON public.users'], $statements);
    }

    #[Test]
    public function itDropsPolicyWithNameOf63Bytes(): void
    {
        $migration      = $this->makeMigration('app_role');
        $longPolicyName = str_repeat('a', 63 - \strlen('app_user_'));

        $migration->callDropPolicy('users', $longPolicyName);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            ["DROP POLICY IF EXISTS app_user_{$longPolicyName} ON public.users"],
            $statements,
        );
    }

    #[Test]
    public function itThrowsWhenDropPolicyReceivesSchemaQualifiedTable(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(SchemaQualifiedIdentifier::class);

        $migration->callDropPolicy('public.users', 'read');
    }

    #[Test]
    public function itThrowsWhenDropPolicyNameExceeds63Bytes(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(PolicyNameTooLong::class);

        $migration->callDropPolicy('users', str_repeat('a', 60));
    }

    // -------------------------------------------------------------------------
    // grantColumnLevelPrivilegesOnTable
    // -------------------------------------------------------------------------

    #[Test]
    public function itGrantsSingleColumnSinglePrivilege(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callGrantColumnLevelPrivilegesOnTable('users', ['id' => [ColumnPrivilege::SELECT]]);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['GRANT SELECT (id) ON users TO app_user'], $statements);
    }

    #[Test]
    public function itGrantsSingleColumnMultiplePrivileges(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callGrantColumnLevelPrivilegesOnTable('users', ['name' => [ColumnPrivilege::SELECT, ColumnPrivilege::UPDATE]]);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['GRANT SELECT (name), UPDATE (name) ON users TO app_user'], $statements);
    }

    #[Test]
    public function itGrantsMultipleColumnsWithMixedPrivileges(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callGrantColumnLevelPrivilegesOnTable('users', [
            'id'   => [ColumnPrivilege::SELECT],
            'name' => [ColumnPrivilege::SELECT, ColumnPrivilege::UPDATE],
        ]);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['GRANT SELECT (id, name), UPDATE (name) ON users TO app_user'], $statements);
    }

    #[Test]
    public function itThrowsOnInvalidColumnPrivilege(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(InvalidColumnPrivilege::class);

        // @phpstan-ignore argument.type
        $migration->callGrantColumnLevelPrivilegesOnTable('users', ['id' => ['DELETE']]);
    }

    // -------------------------------------------------------------------------
    // revokeColumnLevelPrivilegesOnTable
    // -------------------------------------------------------------------------

    #[Test]
    public function itRevokesColumnLevelSingleColumnSinglePrivilege(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callRevokeColumnLevelPrivilegesOnTable('users', ['id' => [ColumnPrivilege::SELECT]]);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['REVOKE SELECT (id) ON users FROM app_user'], $statements);
    }

    #[Test]
    public function itRevokesColumnLevelSingleColumnMultiplePrivileges(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callRevokeColumnLevelPrivilegesOnTable('users', ['name' => [ColumnPrivilege::SELECT, ColumnPrivilege::UPDATE]]);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['REVOKE SELECT (name), UPDATE (name) ON users FROM app_user'], $statements);
    }

    #[Test]
    public function itRevokesColumnLevelMultipleColumnsWithMixedPrivileges(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callRevokeColumnLevelPrivilegesOnTable('users', [
            'id'   => [ColumnPrivilege::SELECT],
            'name' => [ColumnPrivilege::SELECT, ColumnPrivilege::UPDATE],
        ]);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['REVOKE SELECT (id, name), UPDATE (name) ON users FROM app_user'], $statements);
    }

    #[Test]
    public function itThrowsOnInvalidColumnPrivilegeInRevoke(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(InvalidColumnPrivilege::class);

        // @phpstan-ignore argument.type
        $migration->callRevokeColumnLevelPrivilegesOnTable('users', ['id' => ['DELETE']]);
    }

    // -------------------------------------------------------------------------
    // grantTableLevelPrivileges
    // -------------------------------------------------------------------------

    #[Test]
    public function itAddsGrantSqlWithSinglePrivilege(): void
    {
        $migration = $this->makeMigration('readonly_user');
        $migration->callGrantTableLevelPrivileges('articles', TablePrivilege::SELECT);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['GRANT SELECT ON articles TO readonly_user'], $statements);
    }

    #[Test]
    public function itAddsGrantSqlWithExpandedPrivileges(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callGrantTableLevelPrivileges('audit_log', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE, TablePrivilege::DELETE);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['GRANT SELECT, INSERT, UPDATE, DELETE ON audit_log TO app_user'], $statements);
    }

    #[Test]
    public function itThrowsOnDisallowedTablePrivilegeTruncate(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(InvalidTablePrivilege::class);
        $this->expectExceptionMessageMatches('/not permitted/');

        $migration->callGrantTableLevelPrivileges('users', TablePrivilege::TRUNCATE);
    }

    #[Test]
    public function itThrowsOnDisallowedTablePrivilegeReferences(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(InvalidTablePrivilege::class);
        $this->expectExceptionMessageMatches('/not permitted/');

        $migration->callGrantTableLevelPrivileges('users', TablePrivilege::REFERENCES);
    }

    #[Test]
    public function itThrowsOnDisallowedTablePrivilegeTrigger(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(InvalidTablePrivilege::class);
        $this->expectExceptionMessageMatches('/not permitted/');

        $migration->callGrantTableLevelPrivileges('users', TablePrivilege::TRIGGER);
    }

    // -------------------------------------------------------------------------
    // revokeTableLevelPrivileges
    // -------------------------------------------------------------------------

    #[Test]
    public function itAddsRevokeSqlWithSinglePrivilege(): void
    {
        $migration = $this->makeMigration('readonly_user');
        $migration->callRevokeTableLevelPrivileges('articles', TablePrivilege::SELECT);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['REVOKE SELECT ON articles FROM readonly_user'], $statements);
    }

    #[Test]
    public function itAddsRevokeSqlWithExpandedPrivileges(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callRevokeTableLevelPrivileges('audit_log', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE, TablePrivilege::DELETE);

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['REVOKE SELECT, INSERT, UPDATE, DELETE ON audit_log FROM app_user'], $statements);
    }

    #[Test]
    public function itThrowsOnDisallowedPrivilegeInRevoke(): void
    {
        $migration = $this->makeMigration('app_user');

        $this->expectException(InvalidTablePrivilege::class);
        $this->expectExceptionMessageMatches('/not permitted/');

        $migration->callRevokeTableLevelPrivileges('users', TablePrivilege::TRUNCATE);
    }

    // -------------------------------------------------------------------------
    // grantSequencePrivileges
    // -------------------------------------------------------------------------

    #[Test]
    public function itGrantsUsageOnSequence(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callGrantSequencePrivileges('users', 'id');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            [<<<'SQL'
            DO $$
            BEGIN
                EXECUTE format(
                    'GRANT USAGE ON SEQUENCE %s TO app_user',
                    pg_get_serial_sequence('users', 'id')
                );
            END
            $$
            SQL],
            $statements,
        );
    }

    #[Test]
    public function itInterpolatesTableAndColumnIntoSequenceGrant(): void
    {
        $migration = $this->makeMigration('deploy_user');
        $migration->callGrantSequencePrivileges('articles', 'article_id');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            [<<<'SQL'
            DO $$
            BEGIN
                EXECUTE format(
                    'GRANT USAGE ON SEQUENCE %s TO deploy_user',
                    pg_get_serial_sequence('articles', 'article_id')
                );
            END
            $$
            SQL],
            $statements,
        );
    }

    // -------------------------------------------------------------------------
    // revokeSequencePrivileges
    // -------------------------------------------------------------------------

    #[Test]
    public function itRevokesUsageOnSequence(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callRevokeSequencePrivileges('users', 'id');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            [<<<'SQL'
            DO $$
            BEGIN
                EXECUTE format(
                    'REVOKE USAGE ON SEQUENCE %s FROM app_user',
                    pg_get_serial_sequence('users', 'id')
                );
            END
            $$
            SQL],
            $statements,
        );
    }

    #[Test]
    public function itInterpolatesTableAndColumnIntoSequenceRevoke(): void
    {
        $migration = $this->makeMigration('deploy_user');
        $migration->callRevokeSequencePrivileges('articles', 'article_id');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(
            [<<<'SQL'
            DO $$
            BEGIN
                EXECUTE format(
                    'REVOKE USAGE ON SEQUENCE %s FROM deploy_user',
                    pg_get_serial_sequence('articles', 'article_id')
                );
            END
            $$
            SQL],
            $statements,
        );
    }

    // -------------------------------------------------------------------------
    // grantFunctionPrivileges / revokeFunctionPrivileges
    // -------------------------------------------------------------------------

    #[Test]
    public function itGrantsExecuteOnFunction(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callGrantFunctionPrivileges('calculate_total');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['GRANT EXECUTE ON FUNCTION calculate_total TO app_user'], $statements);
    }

    #[Test]
    public function itInterpolatesFunctionNameIntoFunctionGrant(): void
    {
        $migration = $this->makeMigration('deploy_user');
        $migration->callGrantFunctionPrivileges('calculate_total(integer, integer)');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['GRANT EXECUTE ON FUNCTION calculate_total(integer, integer) TO deploy_user'], $statements);
    }

    #[Test]
    public function itRevokesExecuteOnFunction(): void
    {
        $migration = $this->makeMigration('app_user');
        $migration->callRevokeFunctionPrivileges('calculate_total');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['REVOKE EXECUTE ON FUNCTION calculate_total FROM app_user'], $statements);
    }

    #[Test]
    public function itInterpolatesFunctionNameIntoFunctionRevoke(): void
    {
        $migration = $this->makeMigration('deploy_user');
        $migration->callRevokeFunctionPrivileges('calculate_total(integer, integer)');

        $statements = array_map(
            static fn ($q) => $q->getStatement(),
            $migration->getSql(),
        );

        self::assertSame(['REVOKE EXECUTE ON FUNCTION calculate_total(integer, integer) FROM deploy_user'], $statements);
    }
}
