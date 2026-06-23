<?php

declare(strict_types=1);

namespace App\User\Application\EventProjection;

use App\SharedKernel\Application\EventStore\EventStoreInterface;
use App\User\Domain\Aggregate\User;
use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;

final readonly class UpdateUserProjectionHandler
{
    public function __construct(
        private EventStoreInterface $eventStore,
        private UserProjectionRepositoryInterface $projectionRepository,
    ) {
    }

    public function __invoke(UpdateUserProjectionMessage $message): void
    {
        $events = $this->eventStore->loadEvents('user', $message->aggregateId);

        if ([] === $events) {
            return;
        }

        $user = User::reconstitute($events);

        $this->projectionRepository->upsert(UserProjection::fromAggregate($user));
    }
}
