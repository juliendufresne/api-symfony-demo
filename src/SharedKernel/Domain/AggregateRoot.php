<?php

declare(strict_types=1);

namespace App\SharedKernel\Domain;

abstract class AggregateRoot
{
    /** @var list<DomainEvent> */
    private array $pendingEvents = [];

    public private(set) int $version = 0;

    public function advanceVersion(int $count): void
    {
        $this->version += $count;
    }

    protected function raise(DomainEvent $event): void
    {
        $this->pendingEvents[] = $event;
        $this->apply($event);
    }

    /** @return list<DomainEvent> */
    public function pullPendingEvents(): array
    {
        $events              = $this->pendingEvents;
        $this->pendingEvents = [];

        return $events;
    }

    abstract protected function apply(DomainEvent $event): void;

    /**
     * @param list<DomainEvent> $events
     */
    public static function reconstitute(array $events): static
    {
        /** @var static $instance */
        $instance = new \ReflectionClass(static::class)->newInstanceWithoutConstructor();

        foreach ($events as $event) {
            $instance->apply($event);
            ++$instance->version;
        }

        return $instance;
    }
}
