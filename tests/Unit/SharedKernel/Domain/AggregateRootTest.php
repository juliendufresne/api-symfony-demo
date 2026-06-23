<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Domain;

use App\SharedKernel\Domain\AggregateRoot;
use App\SharedKernel\Domain\DomainEvent;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class AggregateRootTest extends TestCase
{
    #[Test]
    public function itReturnsAllEvents(): void
    {
        $aggregate = new class extends AggregateRoot {
            public function raiseEvent(DomainEvent $event): void
            {
                $this->raise($event);
            }

            protected function apply(DomainEvent $event): void
            {
            }
        };

        $event = self::createStub(DomainEvent::class);

        $aggregate->raiseEvent($event);
        $aggregate->raiseEvent($event);

        self::assertCount(2, $aggregate->pullPendingEvents());
        self::assertCount(0, $aggregate->pullPendingEvents(), 'Events should be consumed');
    }

    #[Test]
    public function raisingAnEventAppliesItToTheAggregate(): void
    {
        $aggregate = new class extends AggregateRoot {
            /** @var list<DomainEvent> */
            public array $appliedEvents = [];

            public function raiseEvent(DomainEvent $event): void
            {
                $this->raise($event);
            }

            protected function apply(DomainEvent $event): void
            {
                $this->appliedEvents[] = $event;
            }
        };

        $event = self::createStub(DomainEvent::class);

        $aggregate->raiseEvent($event);

        self::assertSame([$event], $aggregate->appliedEvents);
    }

    #[Test]
    public function advanceVersionIncrementsVersion(): void
    {
        $aggregate = new class extends AggregateRoot {
            protected function apply(DomainEvent $event): void
            {
            }
        };

        $aggregate->advanceVersion(3);

        self::assertSame(3, $aggregate->version);
    }

    #[Test]
    public function advanceVersionAccumulatesAcrossMultipleCalls(): void
    {
        $aggregate = new class extends AggregateRoot {
            protected function apply(DomainEvent $event): void
            {
            }
        };

        $aggregate->advanceVersion(2);
        $aggregate->advanceVersion(3);

        self::assertSame(5, $aggregate->version);
    }
}
