<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine;

use App\SharedKernel\Application\EventStore\EventStoreInterface;
use App\SharedKernel\Domain\DomainEvent;
use App\SharedKernel\Domain\Exception\ConcurrencyException;
use App\SharedKernel\Infrastructure\Doctrine\Exception\InvalidStoredEventException;
use App\SharedKernel\Infrastructure\Doctrine\Exception\UnknownEventTypeException;
use Doctrine\DBAL\Connection;
use Doctrine\DBAL\Exception\UniqueConstraintViolationException;

final readonly class DoctrineEventStore implements EventStoreInterface
{
    /**
     * @param array<string, class-string<DomainEvent>> $eventClassMap maps eventType string → FQCN
     */
    public function __construct(
        private Connection $connection,
        private string $tableName,
        private string $aggregateTypeCast,
        private array $eventClassMap,
        private string $aggregateIdCast = 'uuid',
    ) {
    }

    /** @param list<DomainEvent> $events */
    public function append(string $aggregateType, string $aggregateId, int $expectedVersion, array $events): void
    {
        if ([] === $events) {
            return;
        }

        $version = $expectedVersion;

        $this->connection->beginTransaction();
        try {
            foreach ($events as $event) {
                ++$version;

                $this->connection->executeStatement(
                    "INSERT INTO {$this->tableName} (aggregate_type, aggregate_id, version, event_type, event)
                     VALUES (CAST(:type AS {$this->aggregateTypeCast}), CAST(:id AS {$this->aggregateIdCast}), :version, :event_type, CAST(:event AS jsonb))",
                    [
                        'type'       => $aggregateType,
                        'id'         => $aggregateId,
                        'version'    => $version,
                        'event_type' => $event->eventType(),
                        'event'      => json_encode($event->toPayload(), \JSON_THROW_ON_ERROR),
                    ],
                );
            }

            $this->connection->commit();
        } catch (UniqueConstraintViolationException $e) {
            $this->connection->rollBack();
            throw new ConcurrencyException(\sprintf("Concurrent modification detected for %s '%s'.", $aggregateType, $aggregateId), previous: $e);
        } catch (\Throwable $e) {
            $this->connection->rollBack();
            throw $e;
        }
    }

    /** @return list<DomainEvent> */
    public function loadEvents(string $aggregateType, string $aggregateId): array
    {
        $rows = $this->connection->fetchAllAssociative(
            "SELECT event FROM {$this->tableName}
             WHERE aggregate_type = CAST(:type AS {$this->aggregateTypeCast})
               AND aggregate_id = CAST(:id AS {$this->aggregateIdCast})
             ORDER BY version ASC",
            ['type' => $aggregateType, 'id' => $aggregateId],
        );

        $events = [];

        foreach ($rows as $row) {
            $json = $row['event'];
            if (!\is_string($json)) {
                throw new \RuntimeException("Expected JSON string in {$this->tableName}.event column.");
            }

            $events[] = $this->deserialize($json);
        }

        return $events;
    }

    private function deserialize(string $json): DomainEvent
    {
        /** @var array<string, mixed> $data */
        $data = json_decode($json, true, flags: \JSON_THROW_ON_ERROR);
        $type = $data['type'] ?? null;
        if (!\is_string($type)) {
            throw InvalidStoredEventException::missingType();
        }

        $class = $this->eventClassMap[$type] ?? throw UnknownEventTypeException::forType($type);

        return $class::fromPayload($data);
    }
}
