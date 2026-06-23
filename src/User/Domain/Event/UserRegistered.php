<?php

declare(strict_types=1);

namespace App\User\Domain\Event;

use App\SharedKernel\Domain\DomainEvent;
use App\SharedKernel\Domain\Exception\InvalidEventPayloadException;

final readonly class UserRegistered implements DomainEvent
{
    public function __construct(
        private string $aggregateId,
        public string $email,
        public string $passwordHash,
        private \DateTimeImmutable $occurredAt,
    ) {
    }

    public function aggregateId(): string
    {
        return $this->aggregateId;
    }

    public function occurredAt(): \DateTimeImmutable
    {
        return $this->occurredAt;
    }

    public function eventType(): string
    {
        return 'user-registered';
    }

    /** @return array<string, mixed> */
    public function toPayload(): array
    {
        return [
            'type'         => $this->eventType(),
            'aggregateId'  => $this->aggregateId,
            'email'        => $this->email,
            'passwordHash' => $this->passwordHash,
            'occurredAt'   => $this->occurredAt->format(\DateTimeInterface::ATOM),
        ];
    }

    /** @param array<string, mixed> $data */
    public static function fromPayload(array $data): static
    {
        return new self(
            self::requireString($data, 'aggregateId'),
            self::requireString($data, 'email'),
            self::requireString($data, 'passwordHash'),
            new \DateTimeImmutable(self::requireString($data, 'occurredAt')),
        );
    }

    /** @param array<string, mixed> $data */
    private static function requireString(array $data, string $key): string
    {
        $value = $data[$key] ?? null;
        if (!\is_string($value)) {
            throw InvalidEventPayloadException::missingKey($key);
        }

        return $value;
    }
}
