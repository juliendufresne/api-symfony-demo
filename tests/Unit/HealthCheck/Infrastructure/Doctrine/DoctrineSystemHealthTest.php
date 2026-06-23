<?php

declare(strict_types=1);

namespace App\Tests\Unit\HealthCheck\Infrastructure\Doctrine;

use App\HealthCheck\Infrastructure\Doctrine\DoctrineSystemHealth;
use Doctrine\DBAL\Connection;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class DoctrineSystemHealthTest extends TestCase
{
    #[Test]
    public function itReturnsDatabaseTrueWhenQuerySucceeds(): void
    {
        $connection = $this->createMock(Connection::class);
        $connection->expects($this->once())
            ->method('fetchOne')
            ->with('SELECT 1')
            ->willReturn('1');

        $health = new DoctrineSystemHealth($connection);
        $result = $health->check();

        self::assertSame(['database' => true], $result);
    }

    #[Test]
    public function itReturnsDatabaseFalseWhenQueryThrows(): void
    {
        $connection = $this->createMock(Connection::class);
        $connection->expects($this->once())
            ->method('fetchOne')
            ->willThrowException(new \RuntimeException('Connection refused'));

        $health = new DoctrineSystemHealth($connection);
        $result = $health->check();

        self::assertSame(['database' => false], $result);
    }
}
