<?php

declare(strict_types=1);

namespace App\User\Application\Query;

final readonly class UserResponse
{
    public function __construct(
        public string $id,
        public string $email,
        public \DateTimeImmutable $createdAt,
    ) {
    }
}
