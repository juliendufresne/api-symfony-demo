<?php

declare(strict_types=1);

namespace App\SharedKernel\Domain;

interface DomainEvent
{
    public function aggregateId(): string;

    public function occurredAt(): \DateTimeImmutable;

    public function eventType(): string;

    /** @return array<string, mixed> */
    public function toPayload(): array;

    /** @param array<string, mixed> $data */
    public static function fromPayload(array $data): static;
}
