<?php

declare(strict_types=1);

namespace App\User\Domain\ReadModel;

use App\User\Domain\Aggregate\User;

final readonly class UserProjection
{
    public function __construct(
        public string $id,
        public string $email,
        public string $passwordHash,
        public \DateTimeImmutable $createdAt,
    ) {
    }

    public static function fromAggregate(User $user): self
    {
        return new self(
            id: $user->id->getValue(),
            email: $user->email->getValue(),
            passwordHash: $user->passwordHash->getValue(),
            createdAt: $user->createdAt,
        );
    }
}
