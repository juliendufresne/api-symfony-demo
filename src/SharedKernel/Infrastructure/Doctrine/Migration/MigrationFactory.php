<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration;

use Doctrine\DBAL\Connection;
use Doctrine\Migrations\AbstractMigration as DoctrineMigration;
use Doctrine\Migrations\Version\MigrationFactory as MigrationFactoryInterface;
use Psr\Log\LoggerInterface;

/**
 * Custom migration factory that injects DB_ROLE_APP and DB_SCHEMA into
 * every migration instance.
 *
 * Doctrine Migrations resolves the factory via its own DI container, which the
 * DoctrineMigrationsBundle bridges to Symfony's container. The bundle is told to
 * use this service in config/packages/doctrine_migrations.yaml:
 *
 * ```
 *   doctrine_migrations:
 *     services:
 *       Doctrine\Migrations\Version\MigrationFactory: App\SharedKernel\Infrastructure\Migration\MigrationFactory
 * ```
 *
 * DB_ROLE_APP and DB_SCHEMA are plain env vars (not secrets) set on the
 * migration ECS task at deployment time. For production and staging the schema is
 * 'public'; for preview environments it is 'preview_N' (injected by CI).
 */
final readonly class MigrationFactory implements MigrationFactoryInterface
{
    public function __construct(
        private Connection $connection,
        private LoggerInterface $logger,
        private string $appUser,
        private string $schema,
    ) {
    }

    public function createVersion(string $migrationClassName): DoctrineMigration
    {
        $migration = new $migrationClassName(
            $this->connection,
            $this->logger,
            $this->appUser,
            $this->schema,
        );

        \assert($migration instanceof DoctrineMigration);

        return $migration;
    }
}
