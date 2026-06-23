<?php

declare(strict_types=1);

namespace DoctrineMigrations;

use App\SharedKernel\Infrastructure\Doctrine\Migration\AbstractMigration;
use Doctrine\DBAL\Schema\Schema;

final class Version19700101000000 extends AbstractMigration
{
    public function getDescription(): string
    {
        return 'Create email type for every email columns used in the project';
    }

    public function up(Schema $schema): void
    {
        // email max length:
        //  - RFC 3696 mentions 320 characters https://www.rfc-editor.org/rfc/rfc3696#section-3
        //  - errata ID 1003 state that an email is only usable if it's less than 256 characters https://www.rfc-editor.org/errata/eid1003
        //  - use 255 characters so the email length is stored in one byte instead of two
        $this->addSql('CREATE DOMAIN email_type AS VARCHAR(255)');
    }

    public function down(Schema $schema): void
    {
        $this->addSql('DROP DOMAIN email_type');
    }
}
