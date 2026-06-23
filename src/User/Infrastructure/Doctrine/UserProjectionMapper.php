<?php

declare(strict_types=1);

namespace App\User\Infrastructure\Doctrine;

use App\User\Domain\ReadModel\UserProjection;
use Symfony\Component\Uid\Uuid;

final readonly class UserProjectionMapper
{
    public function toOrm(UserProjection $projection, ?UserProjectionOrmEntity $existing = null): UserProjectionOrmEntity
    {
        $orm               = $existing ?? new UserProjectionOrmEntity();
        $orm->id           = Uuid::fromString($projection->id);
        $orm->email        = $projection->email;
        $orm->passwordHash = $projection->passwordHash;
        $orm->createdAt    = $projection->createdAt;

        return $orm;
    }

    public function toReadModel(UserProjectionOrmEntity $orm): UserProjection
    {
        return new UserProjection(
            id: $orm->id->toRfc4122(),
            email: $orm->email,
            passwordHash: $orm->passwordHash,
            createdAt: $orm->createdAt,
        );
    }
}
