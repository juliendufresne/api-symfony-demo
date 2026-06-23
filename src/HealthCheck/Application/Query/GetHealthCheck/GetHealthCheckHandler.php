<?php

declare(strict_types=1);

namespace App\HealthCheck\Application\Query\GetHealthCheck;

use App\HealthCheck\Application\Port\SystemHealthPort;

final readonly class GetHealthCheckHandler
{
    public function __construct(private SystemHealthPort $healthPort)
    {
    }

    public function __invoke(GetHealthCheckQuery $query): HealthCheckResult
    {
        $checks   = $this->healthPort->check();
        $degraded = \in_array(false, $checks, strict: true);

        return new HealthCheckResult(
            status: $degraded ? 'degraded' : 'ok',
            checks: $checks,
        );
    }
}
