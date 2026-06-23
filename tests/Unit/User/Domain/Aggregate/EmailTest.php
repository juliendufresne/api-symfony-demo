<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Domain\Aggregate;

use App\SharedKernel\Domain\DomainEvent;
use App\SharedKernel\Domain\Exception\UnknownDomainEventException;
use App\User\Domain\Aggregate\Email;
use App\User\Domain\Event\EmailClaimed;
use App\User\Domain\Event\EmailReleased;
use App\User\Domain\Event\EmailReserved;
use App\User\Domain\Exception\EmailAlreadyUsedException;
use App\User\Domain\ValueObject\Email as EmailValue;
use App\User\Domain\ValueObject\UserId;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class EmailTest extends TestCase
{
    private const EMAIL  = 'alice@example.com';
    private const UUID_A = '00000000-0000-7000-8000-000000000001';
    private const UUID_B = '00000000-0000-7000-8000-000000000002';

    private function emailValue(): EmailValue
    {
        return EmailValue::from(self::EMAIL);
    }

    private function userId(string $uuid = self::UUID_A): UserId
    {
        return new UserId($uuid);
    }

    #[Test]
    public function createReturnsAvailableAggregateAtVersionZero(): void
    {
        $email = Email::create($this->emailValue());

        self::assertSame([], $email->pullPendingEvents());
        self::assertSame(0, $email->version);
    }

    #[Test]
    public function reserveRaisesEmailReservedEvent(): void
    {
        $email = Email::create($this->emailValue());
        $email->reserve($this->userId());

        $events = $email->pullPendingEvents();

        self::assertCount(1, $events);
        self::assertInstanceOf(EmailReserved::class, $events[0]);
        self::assertSame(self::EMAIL, $events[0]->aggregateId());
        self::assertSame(self::UUID_A, $events[0]->userId);
    }

    #[Test]
    public function reserveThrowsWhenEmailIsUsed(): void
    {
        $events = $this->buildEvents(reserved: true, claimed: true);
        /** @var Email $email */
        $email = Email::reconstitute($events);

        $this->expectException(EmailAlreadyUsedException::class);

        $email->reserve($this->userId(self::UUID_B));
    }

    #[Test]
    public function reserveThrowsWhenEmailIsActivelyReserved(): void
    {
        $reservedUntil = new \DateTimeImmutable('+60 seconds');
        $event         = new EmailReserved(self::EMAIL, self::UUID_A, $reservedUntil, new \DateTimeImmutable());

        /** @var Email $email */
        $email = Email::reconstitute([$event]);

        $this->expectException(EmailAlreadyUsedException::class);

        $email->reserve($this->userId(self::UUID_B));
    }

    #[Test]
    public function reserveThrowsWhenReservationExpiresAtExactlyNow(): void
    {
        $t     = new \DateTimeImmutable('2000-01-01T00:00:00+00:00');
        $event = new EmailReserved(self::EMAIL, self::UUID_A, $t, new \DateTimeImmutable());
        /** @var Email $email */
        $email = Email::reconstitute([$event]);

        $this->expectException(EmailAlreadyUsedException::class);

        $email->reserve($this->userId(self::UUID_B), $t); // now == reservedUntil
    }

    #[Test]
    public function reserveSucceedsWhenPreviousReservationIsExpired(): void
    {
        $expiredUntil = new \DateTimeImmutable('-1 second');
        $event        = new EmailReserved(self::EMAIL, self::UUID_A, $expiredUntil, new \DateTimeImmutable());

        /** @var Email $email */
        $email = Email::reconstitute([$event]);
        $email->reserve($this->userId(self::UUID_B));

        $events = $email->pullPendingEvents();

        self::assertCount(1, $events);
        self::assertInstanceOf(EmailReserved::class, $events[0]);
        self::assertSame(self::UUID_B, $events[0]->userId);
    }

    #[Test]
    public function releaseRaisesEmailReleasedWhenOwnerMatches(): void
    {
        $events = $this->buildEvents(reserved: true);
        /** @var Email $email */
        $email = Email::reconstitute($events);
        $email->release($this->userId(self::UUID_A));

        $pending = $email->pullPendingEvents();

        self::assertCount(1, $pending);
        self::assertInstanceOf(EmailReleased::class, $pending[0]);
        self::assertSame(self::UUID_A, $pending[0]->userId);
    }

    #[Test]
    public function releaseIsNoopWhenCallerIsNotOwner(): void
    {
        $events = $this->buildEvents(reserved: true);
        /** @var Email $email */
        $email = Email::reconstitute($events);
        $email->release($this->userId(self::UUID_B));

        self::assertSame([], $email->pullPendingEvents());
    }

    #[Test]
    public function claimRaisesEmailClaimedEvent(): void
    {
        $events = $this->buildEvents(reserved: true);
        /** @var Email $email */
        $email = Email::reconstitute($events);
        $email->claim($this->userId(self::UUID_A));

        $pending = $email->pullPendingEvents();

        self::assertCount(1, $pending);
        self::assertInstanceOf(EmailClaimed::class, $pending[0]);
        self::assertSame(self::UUID_A, $pending[0]->userId);
    }

    #[Test]
    public function reconstituteRestoresReservedState(): void
    {
        $events = $this->buildEvents(reserved: true);
        /** @var Email $email */
        $email = Email::reconstitute($events);

        self::assertSame(self::EMAIL, $email->email->getValue());
        self::assertSame(1, $email->version);
    }

    #[Test]
    public function reconstituteRestoresAvailableStateAfterRelease(): void
    {
        $events = $this->buildEvents(reserved: true, released: true);
        /** @var Email $email */
        $email = Email::reconstitute($events);

        self::assertSame(2, $email->version);

        $email->reserve($this->userId(self::UUID_B));
        self::assertCount(1, $email->pullPendingEvents());
    }

    #[Test]
    public function reconstituteRestoresUsedStateAfterClaim(): void
    {
        $events = $this->buildEvents(reserved: true, claimed: true);
        /** @var Email $email */
        $email = Email::reconstitute($events);

        self::assertSame(2, $email->version);

        $this->expectException(EmailAlreadyUsedException::class);
        $email->reserve($this->userId(self::UUID_B));
    }

    #[Test]
    public function pullPendingEventsEmptiesListOnSecondCall(): void
    {
        $email = Email::create($this->emailValue());
        $email->reserve($this->userId());
        $email->pullPendingEvents();

        self::assertSame([], $email->pullPendingEvents());
    }

    #[Test]
    public function reserveThrowsAlreadyInUseMessageWhenEmailIsClaimed(): void
    {
        $events = $this->buildEvents(reserved: true, claimed: true);
        /** @var Email $email */
        $email = Email::reconstitute($events);

        $this->expectException(EmailAlreadyUsedException::class);
        $this->expectExceptionMessage('is already in use');

        $email->reserve($this->userId(self::UUID_B));
    }

    #[Test]
    public function reserveSucceedsWhenStatusIsAvailableRegardlessOfReservedUntil(): void
    {
        /** @var Email $email */
        $email = (new \ReflectionClass(Email::class))->newInstanceWithoutConstructor();
        (new \ReflectionProperty(Email::class, 'email'))->setValue($email, $this->emailValue());
        (new \ReflectionProperty(Email::class, 'status'))->setValue($email, \App\User\Domain\Aggregate\EmailStatus::Available);
        (new \ReflectionProperty(Email::class, 'reservedUntil'))->setValue($email, new \DateTimeImmutable('+60 seconds'));

        $email->reserve($this->userId());

        self::assertCount(1, $email->pullPendingEvents());
    }

    #[Test]
    public function applyThrowsOnUnknownEventType(): void
    {
        $unknownEvent = new class implements DomainEvent {
            public function aggregateId(): string
            {
                return 'unknown@example.com';
            }

            public function occurredAt(): \DateTimeImmutable
            {
                return new \DateTimeImmutable();
            }

            public function eventType(): string
            {
                return 'UnknownEvent';
            }

            /** @return array<string, mixed> */
            public function toPayload(): array
            {
                return [];
            }

            /** @param array<string, mixed> $data */
            public static function fromPayload(array $data): static
            {
                throw new \RuntimeException('Not implemented');
            }
        };

        $this->expectException(UnknownDomainEventException::class);
        $this->expectExceptionMessage("Aggregate 'App\User\Domain\Aggregate\Email' cannot apply unknown event type 'UnknownEvent'.");

        Email::reconstitute([$unknownEvent]);
    }

    /** @return list<EmailReserved|EmailReleased|EmailClaimed> */
    private function buildEvents(
        bool $reserved = false,
        bool $released = false,
        bool $claimed = false,
    ): array {
        $events = [];

        if ($reserved) {
            $events[] = new EmailReserved(
                self::EMAIL,
                self::UUID_A,
                new \DateTimeImmutable('+30 seconds'),
                new \DateTimeImmutable(),
            );
        }

        if ($released) {
            $events[] = new EmailReleased(self::EMAIL, self::UUID_A, new \DateTimeImmutable());
        }

        if ($claimed) {
            $events[] = new EmailClaimed(self::EMAIL, self::UUID_A, new \DateTimeImmutable());
        }

        return $events;
    }
}
