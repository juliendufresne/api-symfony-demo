<?php

declare(strict_types=1);

namespace App\HealthCheck\Application\Port;

interface SystemHealthPort
{
    /** @return array<string, bool> */
    public function check(): array;
}
