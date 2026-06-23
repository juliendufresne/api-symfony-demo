<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Application\Query\GetUser;

use App\User\Application\Query\GetUser\GetUserQuery;
use App\User\Application\Query\GetUser\GetUserQueryHandler;
use App\User\Application\Query\UserResponse;
use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class GetUserQueryHandlerTest extends TestCase
{
    private const UUID = '00000000-0000-7000-8000-000000000001';

    private function makeProjection(): UserProjection
    {
        return new UserProjection(
            id: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhash',
            createdAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );
    }

    #[Test]
    public function itReturnsAUserResponseWhenProjectionIsFound(): void
    {
        $projection = $this->makeProjection();

        $repository = self::createMock(UserProjectionRepositoryInterface::class);
        $repository->expects($this->once())
            ->method('findById')
            ->willReturn($projection);

        $handler = new GetUserQueryHandler($repository);
        $result  = $handler(new GetUserQuery(self::UUID));

        self::assertInstanceOf(UserResponse::class, $result);
        self::assertSame(self::UUID, $result->id);
        self::assertSame('alice@example.com', $result->email);
        self::assertEquals($projection->createdAt, $result->createdAt);
    }

    #[Test]
    public function itReturnsNullWhenProjectionIsNotFound(): void
    {
        $repository = self::createStub(UserProjectionRepositoryInterface::class);
        $repository->method('findById')->willReturn(null);

        $handler = new GetUserQueryHandler($repository);
        $result  = $handler(new GetUserQuery('00000000-0000-7000-8000-000000000099'));

        self::assertNull($result);
    }
}
