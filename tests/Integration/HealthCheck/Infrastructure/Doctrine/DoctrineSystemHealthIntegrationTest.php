<?php

declare(strict_types=1);

namespace App\Tests\Integration\HealthCheck\Infrastructure\Doctrine;

use App\HealthCheck\Infrastructure\Doctrine\DoctrineSystemHealth;
use Doctrine\DBAL\Connection;
use PHPUnit\Framework\Attributes\Test;
use Symfony\Bundle\FrameworkBundle\Test\KernelTestCase;

final class DoctrineSystemHealthIntegrationTest extends KernelTestCase
{
    #[Test]
    public function itReturnsDatabaseTrueWithLiveConnection(): void
    {
        self::bootKernel();

        $connection = static::getContainer()->get('doctrine.dbal.default_connection');
        \assert($connection instanceof Connection);

        $health = new DoctrineSystemHealth($connection);
        $result = $health->check();

        self::assertSame(['database' => true], $result);
    }
}
