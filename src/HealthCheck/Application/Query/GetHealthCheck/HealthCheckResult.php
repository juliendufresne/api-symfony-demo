<?php

declare(strict_types=1);

namespace App\HealthCheck\Application\Query\GetHealthCheck;

final readonly class HealthCheckResult
{
    /**
     * @param array<string, bool> $checks
     */
    public function __construct(
        public string $status,
        public array $checks,
    ) {
    }
}
