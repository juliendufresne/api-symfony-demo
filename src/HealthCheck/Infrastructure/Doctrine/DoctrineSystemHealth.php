<?php

declare(strict_types=1);

namespace App\HealthCheck\Infrastructure\Doctrine;

use App\HealthCheck\Application\Port\SystemHealthPort;
use Doctrine\DBAL\Connection;

final readonly class DoctrineSystemHealth implements SystemHealthPort
{
    public function __construct(private Connection $connection)
    {
    }

    public function check(): array
    {
        try {
            $this->connection->fetchOne('SELECT 1');

            return ['database' => true];
        } catch (\Throwable) {
            return ['database' => false];
        }
    }
}
