<?php

declare(strict_types=1);

namespace App\User\Application\Query\GetUser;

use App\User\Application\Query\UserResponse;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;
use App\User\Domain\ValueObject\UserId;

final readonly class GetUserQueryHandler
{
    public function __construct(
        private UserProjectionRepositoryInterface $repository,
    ) {
    }

    public function __invoke(GetUserQuery $query): ?UserResponse
    {
        $projection = $this->repository->findById(new UserId($query->id));

        if (null === $projection) {
            return null;
        }

        return new UserResponse(
            id: $projection->id,
            email: $projection->email,
            createdAt: $projection->createdAt,
        );
    }
}
