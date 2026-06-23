<?php

declare(strict_types=1);

namespace App\User\Infrastructure\Doctrine;

use App\SharedKernel\Application\EventStore\EventStoreInterface;
use App\User\Domain\Aggregate\User;
use App\User\Domain\Repository\UserEventRepositoryInterface;
use App\User\Domain\ValueObject\UserId;

final readonly class DoctrineUserEventRepository implements UserEventRepositoryInterface
{
    public function __construct(private EventStoreInterface $eventStore)
    {
    }

    public function save(User $user): void
    {
        $events = $user->pullPendingEvents();

        if ([] === $events) {
            return;
        }

        $this->eventStore->append('user', $user->id->getValue(), $user->version, $events);
        $user->advanceVersion(\count($events));
    }

    public function findById(UserId $id): ?User
    {
        $events = $this->eventStore->loadEvents('user', $id->getValue());

        if ([] === $events) {
            return null;
        }

        return User::reconstitute($events);
    }
}
