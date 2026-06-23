<?php

declare(strict_types=1);

namespace App\User\Domain\Event;

use App\SharedKernel\Domain\DomainEvent;
use App\SharedKernel\Domain\Exception\InvalidEventPayloadException;

final readonly class EmailReleased implements DomainEvent
{
    public function __construct(
        private string $aggregateId,
        public string $userId,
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
        return 'email-released';
    }

    /** @return array<string, mixed> */
    public function toPayload(): array
    {
        return [
            'type'        => $this->eventType(),
            'aggregateId' => $this->aggregateId,
            'userId'      => $this->userId,
            'occurredAt'  => $this->occurredAt->format(\DateTimeInterface::ATOM),
        ];
    }

    /** @param array<string, mixed> $data */
    public static function fromPayload(array $data): static
    {
        return new self(
            self::requireString($data, 'aggregateId'),
            self::requireString($data, 'userId'),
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
