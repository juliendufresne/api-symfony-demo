<?php

declare(strict_types=1);

namespace <namespace>;

use App\SharedKernel\Infrastructure\Doctrine\Migration\AbstractMigration;
use Doctrine\DBAL\Schema\Schema;

/**
* Auto-generated Migration: Please modify to your needs!
*/
final class <className> extends AbstractMigration
{
    public function getDescription(): string
    {
        return '';
    }

    public function up(Schema $schema): void
    {
        <up>

        // Both grant and revoke methods are available in up() and down() — use whichever
        // fits the context. Idiomatic up(): schema changes first, then grant from
        // fine-grained to wider scope.
        //
        // 1. Execute raw SQL for schema or data changes that Doctrine does not generate.
        //$this->addSql(<<<'SQL'
        //    SQL);
        // 2. Activate row level security https://www.postgresql.org/docs/current/ddl-rowsecurity.html
        //$this->enableRowLevelSecurity('table');
        // 3. Create one or more policies that restricts access to rows based on the app user's role.
        //$this->createPolicy('table', 'policy', RlsPolicyType::SELECT, RlsPolicyCommand::MATCH, 'user_id = current_user');
        // 4. Grant selected column-level privileges on a table to the app user.
        //$this->grantColumnLevelPrivilegesOnTable('table', ['column' => ['SELECT']]);
        // 5. Grant table-level privileges to the app user.
        //$this->grantTableLevelPrivileges('table', ['SELECT', 'INSERT', 'UPDATE', 'DELETE']);
        // 6. Grant USAGE on the sequence backing a serial or identity column.
        //$this->grantSequencePrivileges('table', 'column');
        // 7. Grant EXECUTE on a PostgreSQL function or procedure to the app user.
        //$this->grantFunctionPrivileges('function');
    }

    public function down(Schema $schema): void
    {
        <down>

        // Both revoke and grant methods are available in down() and up() — use whichever
        // fits the context. Idiomatic down(): revoke from wider scope to fine-grained
        // first, then undo schema changes.
        //
        // 1. Revoke EXECUTE on a PostgreSQL function or procedure from the app user.
        //$this->revokeFunctionPrivileges('function');
        // 2. Revoke USAGE on the sequence backing a serial or identity column.
        //$this->revokeSequencePrivileges('table', 'column');
        // 3. Revoke table-level privileges from the app user.
        //$this->revokeTableLevelPrivileges('table', ['SELECT', 'INSERT', 'UPDATE', 'DELETE']);
        // 4. Revoke selected column-level privileges on a table from the app user.
        //$this->revokeColumnLevelPrivilegesOnTable('table', ['column' => ['SELECT']]);
        // 5. Revoke a policy that restricts access to rows based on the app user's role.
        //$this->dropPolicy('table', 'policy');
        // 6. Deactivate row level security https://www.postgresql.org/docs/current/ddl-rowsecurity.html
        //$this->disableRowLevelSecurity('table');
        // 7. Execute raw SQL to undo schema or data changes.
        //$this->addSql(<<<'SQL'
        //    SQL);

    }<override>
}
