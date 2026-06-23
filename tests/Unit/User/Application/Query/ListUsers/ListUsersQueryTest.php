<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Application\Query\ListUsers;

use App\User\Application\Query\ListUsers\ListUsersQuery;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class ListUsersQueryTest extends TestCase
{
    #[Test]
    public function itUsesDefaultValues(): void
    {
        $query = new ListUsersQuery();

        self::assertSame(1, $query->page);
        self::assertSame(20, $query->perPage);
    }

    #[Test]
    public function itAcceptsExplicitValues(): void
    {
        $query = new ListUsersQuery(page: 3, perPage: 50);

        self::assertSame(3, $query->page);
        self::assertSame(50, $query->perPage);
    }
}
