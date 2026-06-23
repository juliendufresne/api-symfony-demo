<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Domain\Aggregate;

use App\SharedKernel\Domain\DomainEvent;
use App\SharedKernel\Domain\Exception\UnknownDomainEventException;
use App\User\Domain\Aggregate\User;
use App\User\Domain\Event\UserRegistered;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\HashedPassword;
use App\User\Domain\ValueObject\UserId;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class UserTest extends TestCase
{
    private const string UUID = '00000000-0000-7000-8000-000000000001';

    private function register(): User
    {
        return User::register(
            new UserId(self::UUID),
            Email::from('alice@example.com'),
            HashedPassword::fromHash('$2y$04$dummyhashfortest'),
        );
    }

    #[Test]
    public function registerRaisesExactlyOneUserRegisteredEvent(): void
    {
        $user   = $this->register();
        $events = $user->pullPendingEvents();

        self::assertCount(1, $events);
        self::assertInstanceOf(UserRegistered::class, $events[0]);
        self::assertSame(self::UUID, $events[0]->aggregateId());
        self::assertSame('alice@example.com', $events[0]->email);
    }

    #[Test]
    public function pullPendingEventsEmptiesTheListOnSecondCall(): void
    {
        $user = $this->register();
        $user->pullPendingEvents();

        self::assertSame([], $user->pullPendingEvents());
    }

    #[Test]
    public function reconstituteRestoresAggregateState(): void
    {
        $original = $this->register();
        $events   = $original->pullPendingEvents();

        /** @var User $restored */
        $restored = User::reconstitute($events);

        self::assertSame(self::UUID, $restored->id->getValue());
        self::assertSame('alice@example.com', $restored->email->getValue());
        self::assertInstanceOf(\DateTimeImmutable::class, $restored->createdAt);
    }

    #[Test]
    public function reconstituteIncreasesVersionByOnePerEvent(): void
    {
        $original = $this->register();
        $events   = $original->pullPendingEvents();

        /** @var User $restored */
        $restored = User::reconstitute($events);

        self::assertSame(1, $restored->version);
    }

    #[Test]
    public function verifyPasswordReturnsTrueForCorrectPassword(): void
    {
        $hash = password_hash('correctPassword', \PASSWORD_BCRYPT, ['cost' => 4]);

        $user = User::register(
            new UserId(self::UUID),
            Email::from('alice@example.com'),
            HashedPassword::fromHash($hash),
        );

        self::assertTrue($user->verifyPassword('correctPassword'));
    }

    #[Test]
    public function verifyPasswordReturnsFalseForWrongPassword(): void
    {
        $hash = password_hash('correctPassword', \PASSWORD_BCRYPT, ['cost' => 4]);

        $user = User::register(
            new UserId(self::UUID),
            Email::from('alice@example.com'),
            HashedPassword::fromHash($hash),
        );

        self::assertFalse($user->verifyPassword('wrongPassword'));
    }

    #[Test]
    public function applyThrowsOnUnknownEventType(): void
    {
        $unknownEvent = new class implements DomainEvent {
            public function aggregateId(): string
            {
                return '00000000-0000-7000-8000-000000000001';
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
        $this->expectExceptionMessage("Aggregate 'App\User\Domain\Aggregate\User' cannot apply unknown event type 'UnknownEvent'.");

        User::reconstitute([$unknownEvent]);
    }
}
