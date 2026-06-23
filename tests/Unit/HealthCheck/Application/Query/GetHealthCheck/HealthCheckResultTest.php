<?php

declare(strict_types=1);

namespace App\Tests\Unit\HealthCheck\Application\Query\GetHealthCheck;

use App\HealthCheck\Application\Query\GetHealthCheck\HealthCheckResult;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class HealthCheckResultTest extends TestCase
{
    #[Test]
    public function itExposesTheStatusProperty(): void
    {
        $result = new HealthCheckResult(status: 'ok', checks: []);

        self::assertSame('ok', $result->status);
    }

    #[Test]
    public function checksExposesAnEmptyArray(): void
    {
        $result = new HealthCheckResult(status: 'ok', checks: []);

        self::assertSame([], $result->checks);
    }

    #[Test]
    public function checksCanBeProvided(): void
    {
        $result = new HealthCheckResult(status: 'ok', checks: ['database' => true]);

        self::assertSame(['database' => true], $result->checks);
    }

    #[Test]
    public function degradedStatusIsAccepted(): void
    {
        $result = new HealthCheckResult(status: 'degraded', checks: ['database' => false]);

        self::assertSame('degraded', $result->status);
        self::assertFalse($result->checks['database']);
    }
}
