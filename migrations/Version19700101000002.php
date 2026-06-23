<?php

declare(strict_types=1);

namespace DoctrineMigrations;

use App\SharedKernel\Infrastructure\Doctrine\Migration\AbstractMigration;
use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;
use Doctrine\DBAL\Schema\Schema;

final class Version19700101000002 extends AbstractMigration
{
    public function getDescription(): string
    {
        return 'Create cache_items table for Symfony Doctrine DBAL cache adapter';
    }

    public function up(Schema $schema): void
    {
        $this->addSql(<<<'SQL'
            CREATE TABLE cache_items (
                item_id       VARCHAR(255) NOT NULL,
                item_data     BYTEA        NOT NULL,
                item_lifetime INTEGER      DEFAULT NULL,
                item_time     INTEGER      NOT NULL,
                PRIMARY KEY (item_id)
            )
            SQL
        );
        $this->addSql('CREATE INDEX cache_items_expiry_idx ON cache_items (item_lifetime, item_time)');
        $this->grantTableLevelPrivileges(
            'cache_items',
            TablePrivilege::SELECT,
            TablePrivilege::INSERT,
            TablePrivilege::UPDATE,
            TablePrivilege::DELETE,
        );
    }

    public function down(Schema $schema): void
    {
        $this->revokeTableLevelPrivileges(
            'cache_items',
            TablePrivilege::SELECT,
            TablePrivilege::INSERT,
            TablePrivilege::UPDATE,
            TablePrivilege::DELETE,
        );
        $this->addSql('DROP TABLE cache_items');
    }
}
