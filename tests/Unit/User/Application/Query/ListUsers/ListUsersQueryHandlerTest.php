<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Application\Query\ListUsers;

use App\User\Application\Query\ListUsers\ListUsersQuery;
use App\User\Application\Query\ListUsers\ListUsersQueryHandler;
use App\User\Application\Query\UserResponse;
use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class ListUsersQueryHandlerTest extends TestCase
{
    private function makeProjection(string $uuid, string $email): UserProjection
    {
        return new UserProjection(
            id: $uuid,
            email: $email,
            passwordHash: '$2y$04$dummyhash',
            createdAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );
    }

    #[Test]
    public function itReturnsPaginatedResultWithMappedProjections(): void
    {
        $alice = $this->makeProjection('00000000-0000-7000-8000-000000000001', 'alice@example.com');
        $bob   = $this->makeProjection('00000000-0000-7000-8000-000000000002', 'bob@example.com');

        $repository = self::createMock(UserProjectionRepositoryInterface::class);
        $repository->expects($this->once())->method('findPaginated')->with(1, 20)->willReturn([$alice, $bob]);
        $repository->method('count')->willReturn(2);

        $result = new ListUsersQueryHandler($repository)(new ListUsersQuery());

        self::assertSame(2, $result->total);
        self::assertSame(1, $result->page);
        self::assertSame(20, $result->perPage);
        self::assertCount(2, $result->items);
        self::assertContainsOnlyInstancesOf(UserResponse::class, $result->items);
        self::assertFalse($result->hasMore());
    }

    #[Test]
    public function itReturnsHasMoreTrueWhenNotAllItemsFit(): void
    {
        $alice = $this->makeProjection('00000000-0000-7000-8000-000000000001', 'alice@example.com');

        $repository = self::createMock(UserProjectionRepositoryInterface::class);
        $repository->expects($this->once())->method('findPaginated')->with(1, 1)->willReturn([$alice]);
        $repository->method('count')->willReturn(5);

        $result = (new ListUsersQueryHandler($repository))(new ListUsersQuery(page: 1, perPage: 1));

        self::assertTrue($result->hasMore());
    }

    #[Test]
    public function itReturnsEmptyItemsWhenRepositoryIsEmpty(): void
    {
        $repository = self::createStub(UserProjectionRepositoryInterface::class);
        $repository->method('findPaginated')->willReturn([]);
        $repository->method('count')->willReturn(0);

        $result = new ListUsersQueryHandler($repository)(new ListUsersQuery());

        self::assertSame([], $result->items);
        self::assertSame(0, $result->total);
    }
}
