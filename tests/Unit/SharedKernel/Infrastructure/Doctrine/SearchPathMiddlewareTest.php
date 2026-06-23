<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Doctrine;

use App\SharedKernel\Infrastructure\Doctrine\SearchPathMiddleware;
use Doctrine\DBAL\Driver;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class SearchPathMiddlewareTest extends TestCase
{
    #[Test]
    public function itWrapsDriverAndReturnsADriverInstance(): void
    {
        $driver     = self::createStub(Driver::class);
        $middleware = new SearchPathMiddleware('public');

        $wrapped = $middleware->wrap($driver);

        self::assertNotSame($driver, $wrapped);
    }

    #[Test]
    public function itSetsSearchPathOnConnect(): void
    {
        $connection = self::createMock(Driver\Connection::class);
        $connection->expects(self::once())
            ->method('exec')
            ->with('SET search_path TO "public"');

        $driver = self::createStub(Driver::class);
        $driver->method('connect')->willReturn($connection);

        $wrapped = new SearchPathMiddleware('public')->wrap($driver);
        $wrapped->connect([]);
    }

    #[Test]
    public function itUsesTheSchemaNamePassedToConstructor(): void
    {
        $connection = self::createMock(Driver\Connection::class);
        $connection->expects(self::once())
            ->method('exec')
            ->with('SET search_path TO "preview_42"');

        $driver = self::createStub(Driver::class);
        $driver->method('connect')->willReturn($connection);

        $wrapped = new SearchPathMiddleware('preview_42')->wrap($driver);
        $wrapped->connect([]);
    }

    #[Test]
    public function itReturnsTheConnectionFromTheWrappedDriver(): void
    {
        $connection = self::createStub(Driver\Connection::class);

        $driver = self::createStub(Driver::class);
        $driver->method('connect')->willReturn($connection);

        $wrapped = new SearchPathMiddleware('public')->wrap($driver);
        $result  = $wrapped->connect([]);

        self::assertSame($connection, $result);
    }
}
