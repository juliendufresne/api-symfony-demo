<?php

declare(strict_types=1);

namespace App\Tests\Unit\HealthCheck\Application\Query\GetHealthCheck;

use App\HealthCheck\Application\Port\SystemHealthPort;
use App\HealthCheck\Application\Query\GetHealthCheck\GetHealthCheckHandler;
use App\HealthCheck\Application\Query\GetHealthCheck\GetHealthCheckQuery;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class GetHealthCheckHandlerTest extends TestCase
{
    #[Test]
    public function itReturnsOkWhenAllChecksPass(): void
    {
        $port = self::createStub(SystemHealthPort::class);
        $port->method('check')->willReturn(['database' => true]);

        $result = new GetHealthCheckHandler($port)(new GetHealthCheckQuery());

        self::assertSame('ok', $result->status);
        self::assertSame(['database' => true], $result->checks);
    }

    #[Test]
    public function itReturnsDegradedWhenAnyCheckFails(): void
    {
        $port = self::createStub(SystemHealthPort::class);
        $port->method('check')->willReturn(['database' => false]);

        $result = new GetHealthCheckHandler($port)(new GetHealthCheckQuery());

        self::assertSame('degraded', $result->status);
        self::assertSame(['database' => false], $result->checks);
    }

    #[Test]
    public function itReturnsDegradedWhenOnlyOneCheckFails(): void
    {
        $port = self::createStub(SystemHealthPort::class);
        $port->method('check')->willReturn(['database' => true, 'cache' => false]);

        $result = (new GetHealthCheckHandler($port))(new GetHealthCheckQuery());

        self::assertSame('degraded', $result->status);
    }

    #[Test]
    public function itReturnsOkWhenChecksIsEmpty(): void
    {
        $port = self::createStub(SystemHealthPort::class);
        $port->method('check')->willReturn([]);

        $result = (new GetHealthCheckHandler($port))(new GetHealthCheckQuery());

        self::assertSame('ok', $result->status);
        self::assertSame([], $result->checks);
    }
}
