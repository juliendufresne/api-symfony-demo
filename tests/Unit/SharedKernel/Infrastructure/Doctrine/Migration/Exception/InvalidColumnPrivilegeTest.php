<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Doctrine\Migration\Exception;

use App\SharedKernel\Infrastructure\Doctrine\Migration\ColumnPrivilege;
use App\SharedKernel\Infrastructure\Doctrine\Migration\Exception\InvalidColumnPrivilege;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class InvalidColumnPrivilegeTest extends TestCase
{
    #[Test]
    public function itContainsContextInMessageForScalarPrivilege(): void
    {
        $exception = InvalidColumnPrivilege::forPrivilege(
            table: 'users',
            column: 'id',
            privilege: 'DELETE',
        );

        self::assertSame(
            'Invalid column-level privilege "DELETE" on column "id" of table "users". Use one of '.ColumnPrivilege::class.' cases.',
            $exception->getMessage()
        );
    }

    #[Test]
    public function itContainsContextInMessageForNonScalarPrivilege(): void
    {
        $exception = InvalidColumnPrivilege::forPrivilege(
            table: 'users',
            column: 'id',
            privilege: new \stdClass(),
        );

        self::assertSame(
            'Invalid column-level privilege of type "stdClass" on column "id" of table "users". Use one of '.ColumnPrivilege::class.' cases.',
            $exception->getMessage()
        );
    }
}
