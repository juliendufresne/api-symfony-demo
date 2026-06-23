<?php

declare(strict_types=1);

namespace App\SharedKernel\Domain\Exception;

final class UnknownDomainEventException extends DomainException
{
    public static function forEvent(string $eventType, string $aggregateClass): self
    {
        return new self(\sprintf("Aggregate '%s' cannot apply unknown event type '%s'.", $aggregateClass, $eventType));
    }
}
