<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Doctrine\Migration;

use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

class TablePrivilegeTest extends TestCase
{
    #[Test]
    public function itListsAllowedPrivileges(): void
    {
        $expected = array_filter(
            TablePrivilege::cases(),
            static fn (TablePrivilege $p) => $p->isAllowed()
        )
        |> array_values(...);

        self::assertSame($expected, TablePrivilege::allowedPrivileges());
    }

    #[Test]
    public function itOnlyAllowsPrivilegesThatAnApplicationNormallyUses(): void
    {
        self::assertTrue(TablePrivilege::SELECT->isAllowed());
        self::assertTrue(TablePrivilege::INSERT->isAllowed());
        self::assertTrue(TablePrivilege::UPDATE->isAllowed());
        self::assertTrue(TablePrivilege::DELETE->isAllowed());

        self::assertFalse(TablePrivilege::TRUNCATE->isAllowed());
        self::assertFalse(TablePrivilege::REFERENCES->isAllowed());
        self::assertFalse(TablePrivilege::TRIGGER->isAllowed());
        self::assertFalse(TablePrivilege::ALL->isAllowed());
    }
}
