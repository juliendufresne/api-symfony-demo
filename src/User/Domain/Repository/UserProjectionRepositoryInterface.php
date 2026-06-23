<?php

declare(strict_types=1);

namespace App\User\Domain\Repository;

use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\UserId;

interface UserProjectionRepositoryInterface
{
    public function findById(UserId $id): ?UserProjection;

    public function findByEmail(Email $email): ?UserProjection;

    /**
     * @return list<UserProjection>
     */
    public function findPaginated(int $page, int $perPage): array;

    public function count(): int;

    public function upsert(UserProjection $projection): void;
}
