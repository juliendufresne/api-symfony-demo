<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Doctrine\Migration\Exception;

use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\InvalidTablePrivilege;
use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class InvalidTablePrivilegeTest extends TestCase
{
    #[Test]
    public function itContainsContextInMessageForDisallowedPrivilege(): void
    {
        $exception = InvalidTablePrivilege::forDisallowedPrivilege(
            table: 'users',
            privilege: TablePrivilege::TRUNCATE,
        );

        self::assertStringContainsString('TRUNCATE', $exception->getMessage());
        self::assertStringContainsString('users', $exception->getMessage());
        self::assertStringContainsString('SELECT, INSERT, UPDATE, DELETE', $exception->getMessage());
        self::assertStringContainsString('not permitted', $exception->getMessage());
    }
}
