<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine;

use Doctrine\DBAL\Driver;
use Doctrine\DBAL\Driver\Middleware;
use Doctrine\DBAL\Driver\Middleware\AbstractDriverMiddleware;

/**
 * Sets the PostgreSQL search_path immediately after every connection is opened.
 *
 * Injected via the DB_SCHEMA env var (see config/services.yaml):
 *   - 'public'     — production, staging, local dev (equivalent to the PostgreSQL default)
 *   - 'preview_N'  — preview environments (one schema per pull request)
 *
 * This ensures that Doctrine Migrations tracks versions and runs DDL in the
 * correct schema without any migration file needing to reference the schema by name.
 */
final readonly class SearchPathMiddleware implements Middleware
{
    public function __construct(private string $schema)
    {
    }

    public function wrap(Driver $driver): Driver
    {
        $schema = $this->schema;

        return new class($driver, $schema) extends AbstractDriverMiddleware {
            public function __construct(Driver $driver, private readonly string $schema)
            {
                parent::__construct($driver);
            }

            public function connect(array $params): Driver\Connection
            {
                $connection = parent::connect($params);
                $connection->exec(\sprintf('SET search_path TO "%s"', $this->schema));

                return $connection;
            }
        };
    }
}
