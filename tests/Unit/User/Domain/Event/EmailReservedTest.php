<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Domain\Event;

use App\User\Domain\Event\EmailReserved;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class EmailReservedTest extends TestCase
{
    private const EMAIL   = 'alice@example.com';
    private const USER_ID = '00000000-0000-7000-8000-000000000001';

    private function makeEvent(): EmailReserved
    {
        return new EmailReserved(
            aggregateId: self::EMAIL,
            userId: self::USER_ID,
            reservedUntil: new \DateTimeImmutable('1970-01-01T00:00:30+00:00'),
            occurredAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );
    }

    #[Test]
    public function aggregateIdReturnsEmail(): void
    {
        self::assertSame(self::EMAIL, $this->makeEvent()->aggregateId());
    }

    #[Test]
    public function occurredAtReturnsDateTimeImmutable(): void
    {
        $event = $this->makeEvent();
        self::assertSame('1970-01-01T00:00:00+00:00', $event->occurredAt()->format(\DateTimeInterface::ATOM));
    }

    #[Test]
    public function eventTypeReturnsEmailReserved(): void
    {
        self::assertSame('email-reserved', $this->makeEvent()->eventType());
    }

    #[Test]
    public function toPayloadContainsAllRequiredFields(): void
    {
        $payload = $this->makeEvent()->toPayload();

        self::assertSame('email-reserved', $payload['type']);
        self::assertSame(self::EMAIL, $payload['aggregateId']);
        self::assertSame(self::USER_ID, $payload['userId']);
        self::assertArrayHasKey('reservedUntil', $payload);
        self::assertArrayHasKey('occurredAt', $payload);
    }

    #[Test]
    public function fromPayloadRoundTripsCorrectly(): void
    {
        $original = $this->makeEvent();
        $restored = EmailReserved::fromPayload($original->toPayload());

        self::assertSame($original->aggregateId(), $restored->aggregateId());
        self::assertSame($original->userId, $restored->userId);
        self::assertSame(
            $original->reservedUntil->format(\DateTimeInterface::ATOM),
            $restored->reservedUntil->format(\DateTimeInterface::ATOM),
        );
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

        EmailReserved::fromPayload(['type' => 'email-reserved']);
    }
}
