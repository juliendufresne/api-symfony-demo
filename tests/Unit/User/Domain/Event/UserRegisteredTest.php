<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Domain\Event;

use App\User\Domain\Event\UserRegistered;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class UserRegisteredTest extends TestCase
{
    private const UUID  = '00000000-0000-7000-8000-000000000001';
    private const EMAIL = 'alice@example.com';
    private const HASH  = '$2y$04$dummyhashfortest';

    private function makeEvent(): UserRegistered
    {
        return new UserRegistered(
            aggregateId: self::UUID,
            email: self::EMAIL,
            passwordHash: self::HASH,
            occurredAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );
    }

    #[Test]
    public function eventTypeReturnsUserRegistered(): void
    {
        self::assertSame('user-registered', $this->makeEvent()->eventType());
    }

    #[Test]
    public function toPayloadContainsAllRequiredFields(): void
    {
        $payload = $this->makeEvent()->toPayload();

        self::assertSame('user-registered', $payload['type']);
        self::assertSame(self::UUID, $payload['aggregateId']);
        self::assertSame(self::EMAIL, $payload['email']);
        self::assertSame(self::HASH, $payload['passwordHash']);
        self::assertArrayHasKey('occurredAt', $payload);
    }

    #[Test]
    public function fromPayloadRoundTripsCorrectly(): void
    {
        $original = $this->makeEvent();
        $restored = UserRegistered::fromPayload($original->toPayload());

        self::assertSame($original->aggregateId(), $restored->aggregateId());
        self::assertSame($original->email, $restored->email);
        self::assertSame($original->passwordHash, $restored->passwordHash);
        self::assertSame(
            $original->occurredAt()->format(\DateTimeInterface::ATOM),
            $restored->occurredAt()->format(\DateTimeInterface::ATOM),
        );
    }

    #[Test]
    public function fromPayloadThrowsOnMissingRequiredField(): void
    {
        $this->expectException(\RuntimeException::class);
        $this->expectExceptionMessage("Expected string for key 'aggregateId'");

        UserRegistered::fromPayload(['type' => 'user-registered']);
    }
}
