<?php

declare(strict_types=1);

namespace App\SharedKernel\Application\EventStore;

use App\SharedKernel\Domain\DomainEvent;

interface EventStoreInterface
{
    /** @param list<DomainEvent> $events */
    public function append(string $aggregateType, string $aggregateId, int $expectedVersion, array $events): void;

    /** @return list<DomainEvent> */
    public function loadEvents(string $aggregateType, string $aggregateId): array;
}
