<?php

declare(strict_types=1);

namespace DoctrineMigrations;

use App\SharedKernel\Infrastructure\Doctrine\Migration\AbstractMigration;
use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;
use Doctrine\DBAL\Schema\Schema;

final class Version19700101000001 extends AbstractMigration
{
    public function getDescription(): string
    {
        return 'Create tables required for the User bounded context';
    }

    public function up(Schema $schema): void
    {
        // event store for all the events in the bounded context (except email)
        $this->upUserEvents();
        // projections for the read model
        $this->upUserProjections();
        // event store for the email events. Different from the user events
        // because of a different aggregate_id type.
        $this->upEmailEvents();
    }

    public function down(Schema $schema): void
    {
        $this->downUserProjections();
        $this->downUserEvents();
        $this->downEmailEvents();
    }

    protected function upUserEvents(): void
    {
        $this->addSql("CREATE TYPE user_events_aggregate_type AS ENUM ('user')");
        $this->addSql(<<<'SQL'
            CREATE TABLE user_events (
                aggregate_type user_events_aggregate_type NOT NULL,
                aggregate_id   UUID                       NOT NULL,
                version        BIGINT                     NOT NULL,
                event_type     VARCHAR(255)               NOT NULL,
                event          JSONB                      NOT NULL,
                created_at     TIMESTAMPTZ                DEFAULT now(),
                PRIMARY KEY (aggregate_type, aggregate_id, version)
            )
            SQL
        );
        $this->grantTableLevelPrivileges('user_events', TablePrivilege::SELECT, TablePrivilege::INSERT);
    }

    private function downUserEvents(): void
    {
        $this->revokeTableLevelPrivileges('user_events', TablePrivilege::SELECT, TablePrivilege::INSERT);
        $this->addSql('DROP TABLE user_events');
        $this->addSql('DROP TYPE user_events_aggregate_type');
    }

    private function upUserProjections(): void
    {
        // design choice: password_hash use bcrypt which is 60 characters long; migrating to a more
        // recent algorithm in the future would only require a few ms for the database to change the
        // metadata of the column.
        $this->addSql(<<<'SQL'
            CREATE TABLE user_projections (
                id            UUID        NOT NULL,
                email         email_type  NOT NULL,
                password_hash VARCHAR(60) NOT NULL,
                created_at    TIMESTAMPTZ NOT NULL,
                PRIMARY KEY (id)
            )
            SQL
        );
        // note: projections normally don't need unique indexes.
        // We only need the index for fast search by email.
        // Unique is added because of it but could be removed.
        $this->addSql('CREATE UNIQUE INDEX user_projections_uniq_email_idx ON user_projections (email)');
        $this->grantTableLevelPrivileges('user_projections', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE);
    }

    private function downUserProjections(): void
    {
        $this->revokeTableLevelPrivileges('user_projections', TablePrivilege::SELECT, TablePrivilege::INSERT, TablePrivilege::UPDATE);
        $this->addSql('DROP TABLE user_projections');
    }

    private function upEmailEvents(): void
    {
        $this->addSql("CREATE TYPE email_events_aggregate_type AS ENUM ('email')");
        // version is smallint because there's very little chance that an email state varies this much
        $this->addSql(<<<'SQL'
            CREATE TABLE email_events (
                aggregate_type email_events_aggregate_type NOT NULL,
                aggregate_id   email_type                  NOT NULL,
                version        SMALLINT                    NOT NULL,
                event_type     VARCHAR(255)                NOT NULL,
                event          JSONB                       NOT NULL,
                created_at     TIMESTAMPTZ                 DEFAULT now(),
                PRIMARY KEY (aggregate_type, aggregate_id, version)
            )
            SQL
        );
        $this->grantTableLevelPrivileges('email_events', TablePrivilege::SELECT, TablePrivilege::INSERT);
    }

    private function downEmailEvents(): void
    {
        $this->revokeTableLevelPrivileges('email_events', TablePrivilege::SELECT, TablePrivilege::INSERT);
        $this->addSql('DROP TABLE email_events');
        $this->addSql('DROP TYPE email_events_aggregate_type');
    }
}
