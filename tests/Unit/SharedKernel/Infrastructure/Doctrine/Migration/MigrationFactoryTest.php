<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Doctrine\Migration;

use App\SharedKernel\Infrastructure\Doctrine\Migration\AbstractMigration;
use App\SharedKernel\Infrastructure\Doctrine\Migration\MigrationFactory;
use Doctrine\DBAL\Connection;
use Doctrine\DBAL\Platforms\AbstractPlatform;
use Doctrine\DBAL\Schema\AbstractSchemaManager;
use Doctrine\DBAL\Schema\Schema;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Psr\Log\LoggerInterface;

final class MigrationFactoryTest extends TestCase
{
    private Connection $connection;
    private LoggerInterface $logger;

    /** @var class-string<AbstractMigration> */
    private string $migrationClass;

    protected function setUp(): void
    {
        $this->connection = self::createStub(Connection::class);
        $this->connection->method('createSchemaManager')
            ->willReturn(self::createStub(AbstractSchemaManager::class));
        $this->connection->method('getDatabasePlatform')
            ->willReturn(self::createStub(AbstractPlatform::class));

        $this->logger = self::createStub(LoggerInterface::class);

        $this->migrationClass = (new class($this->connection, $this->logger, '', 'public') extends AbstractMigration {
            public function up(Schema $schema): void
            {
            }
        })::class;
    }

    #[Test]
    public function itCreatesMigrationInstanceOfTheRequestedClass(): void
    {
        $factory   = new MigrationFactory($this->connection, $this->logger, 'app_user', 'public');
        $migration = $factory->createVersion($this->migrationClass);

        self::assertInstanceOf($this->migrationClass, $migration);
    }

    #[Test]
    public function itCreatesMigrationThatIsInstanceOfDoctrineMigration(): void
    {
        $factory   = new MigrationFactory($this->connection, $this->logger, 'app_user', 'public');
        $migration = $factory->createVersion($this->migrationClass);

        self::assertSame($this->migrationClass, $migration::class);
    }

    #[Test]
    public function itPassesAppUserToTheMigration(): void
    {
        $factory   = new MigrationFactory($this->connection, $this->logger, 'deploy_user', 'public');
        $migration = $factory->createVersion($this->migrationClass);

        $appUser = (new \ReflectionProperty(AbstractMigration::class, 'appUser'))->getValue($migration);

        self::assertSame('deploy_user', $appUser);
    }
}
