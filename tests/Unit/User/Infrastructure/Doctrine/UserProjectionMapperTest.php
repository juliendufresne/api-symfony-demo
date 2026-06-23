<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Infrastructure\Doctrine;

use App\User\Domain\ReadModel\UserProjection;
use App\User\Infrastructure\Doctrine\UserProjectionMapper;
use App\User\Infrastructure\Doctrine\UserProjectionOrmEntity;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\Uid\Uuid;

final class UserProjectionMapperTest extends TestCase
{
    private const UUID = '00000000-0000-7000-8000-000000000001';

    private function makeProjection(): UserProjection
    {
        return new UserProjection(
            id: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhashfortest',
            createdAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );
    }

    #[Test]
    public function toOrmWithNullExistingCreatesNewEntity(): void
    {
        $mapper = new UserProjectionMapper();
        $orm    = $mapper->toOrm($this->makeProjection(), null);

        self::assertSame(self::UUID, $orm->id->toRfc4122());
        self::assertSame('alice@example.com', $orm->email);
        self::assertSame('$2y$04$dummyhashfortest', $orm->passwordHash);
        self::assertSame('1970-01-01T00:00:00+00:00', $orm->createdAt->format(\DateTimeInterface::ATOM));
    }

    #[Test]
    public function toOrmWithExistingEntityUpdatesItInPlace(): void
    {
        $existing        = new UserProjectionOrmEntity();
        $existing->id    = Uuid::fromString(self::UUID);
        $existing->email = 'old@example.com';

        $mapper = new UserProjectionMapper();
        $result = $mapper->toOrm($this->makeProjection(), $existing);

        self::assertSame($existing, $result);
        self::assertSame('alice@example.com', $result->email);
    }

    #[Test]
    public function toReadModelCreatesProjectionWithCorrectFields(): void
    {
        $orm               = new UserProjectionOrmEntity();
        $orm->id           = Uuid::fromString(self::UUID);
        $orm->email        = 'alice@example.com';
        $orm->passwordHash = '$2y$04$dummyhashfortest';
        $orm->createdAt    = new \DateTimeImmutable('1970-01-01T00:00:00+00:00');

        $mapper     = new UserProjectionMapper();
        $projection = $mapper->toReadModel($orm);

        self::assertSame(self::UUID, $projection->id);
        self::assertSame('alice@example.com', $projection->email);
        self::assertSame('$2y$04$dummyhashfortest', $projection->passwordHash);
        self::assertSame('1970-01-01T00:00:00+00:00', $projection->createdAt->format(\DateTimeInterface::ATOM));
    }
}
