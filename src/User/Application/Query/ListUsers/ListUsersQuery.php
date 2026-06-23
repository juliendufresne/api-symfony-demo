<?php

declare(strict_types=1);

namespace App\User\Application\Query\ListUsers;

final readonly class ListUsersQuery
{
    public function __construct(
        public int $page = 1,
        public int $perPage = 20,
    ) {
    }
}
