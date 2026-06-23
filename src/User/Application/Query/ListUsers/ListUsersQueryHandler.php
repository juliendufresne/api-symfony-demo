<?php

declare(strict_types=1);

namespace App\User\Application\Query\ListUsers;

use App\SharedKernel\Application\PaginatedResult;
use App\User\Application\Query\UserResponse;
use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;

final readonly class ListUsersQueryHandler
{
    public function __construct(
        private UserProjectionRepositoryInterface $repository,
    ) {
    }

    public function __invoke(ListUsersQuery $query): PaginatedResult
    {
        $projections = $this->repository->findPaginated($query->page, $query->perPage);
        $total       = $this->repository->count();

        return new PaginatedResult(
            items: array_map(
                static fn (UserProjection $projection) => new UserResponse(
                    id: $projection->id,
                    email: $projection->email,
                    createdAt: $projection->createdAt,
                ),
                $projections,
            ),
            total: $total,
            page: $query->page,
            perPage: $query->perPage,
        );
    }
}
