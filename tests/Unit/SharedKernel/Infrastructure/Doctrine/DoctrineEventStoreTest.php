<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Doctrine;

use App\SharedKernel\Domain\DomainEvent;
use App\SharedKernel\Domain\Exception\ConcurrencyException;
use App\SharedKernel\Infrastructure\Doctrine\DoctrineEventStore;
use App\User\Domain\Event\UserRegistered;
use Doctrine\DBAL\Connection;
use Doctrine\DBAL\Exception\UniqueConstraintViolationException;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class DoctrineEventStoreTest extends TestCase
{
    private const UUID = '00000000-0000-7000-8000-000000000001';

    /** @return array<string, class-string<DomainEvent>> */
    private function eventClassMap(): array
    {
        return ['user-registered' => UserRegistered::class];
    }

    private function makeStore(Connection $connection): DoctrineEventStore
    {
        return new DoctrineEventStore($connection, 'user_events', 'user_events_aggregate_type', $this->eventClassMap(), 'uuid');
    }

    #[Test]
    public function appendInsertsOneRowPerEvent(): void
    {
        $event = new UserRegistered(
            aggregateId: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhash',
            occurredAt: new \DateTimeImmutable(),
        );

        $connection = $this->createMock(Connection::class);
        $connection->expects(self::once())->method('executeStatement');

        $store = $this->makeStore($connection);
        $store->append('user', self::UUID, 0, [$event]);
    }

    #[Test]
    public function appendPassesAllParametersToFetch(): void
    {
        $event = new UserRegistered(
            aggregateId: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhash',
            occurredAt: new \DateTimeImmutable(),
        );

        $connection = self::createMock(Connection::class);
        $parameters = [
            'sql'    => '',
            'params' => [],
        ];
        $connection->expects(self::once())
            ->method('executeStatement')
            ->willReturnCallback(static function (string $sql, array $params) use (&$parameters): int {
                $parameters['sql']    = $sql;
                $parameters['params'] = $params;

                return 0;
            });

        $store = $this->makeStore($connection);
        $store->append('user', self::UUID, 0, [$event]);

        preg_match_all('/:([a-z_]+)/', $parameters['sql'], $matches);
        $keysInSql = $matches[1];
        sort($keysInSql);
        $keysInParams = array_keys($parameters['params']);
        sort($keysInParams);
        self::assertSame($keysInSql, $keysInParams);
    }

    #[Test]
    public function appendIncrementsVersionPerEvent(): void
    {
        $event1 = self::createStub(DomainEvent::class);
        $event1->method('toPayload')->willReturn(['foo' => 'bar']);

        $event2 = self::createStub(DomainEvent::class);
        $event2->method('toPayload')->willReturn(['baz' => 'qux']);

        $connection = $this->createMock(Connection::class);

        $calls = [];
        $connection->expects(self::exactly(2))
            ->method('executeStatement')
            ->willReturnCallback(static function (string $sql, array $params) use (&$calls): int {
                $calls[] = $params;

                return 0;
            });

        $store = $this->makeStore($connection);

        $store->append('user', self::UUID, 0, [$event1, $event2]);

        // Now assert clearly and explicitly
        self::assertCount(2, $calls);

        self::assertSame(1, $calls[0]['version']);
        self::assertSame(2, $calls[1]['version']);
    }

    #[Test]
    public function appendDoesNothingForEmptyEventList(): void
    {
        $connection = $this->createMock(Connection::class);
        $connection->expects(self::never())->method('beginTransaction');
        $connection->expects(self::never())->method('executeStatement');

        $store = $this->makeStore($connection);
        $store->append('user', self::UUID, 0, []);
    }

    #[Test]
    public function appendWrapsInsertsInTransaction(): void
    {
        $event = new UserRegistered(
            aggregateId: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhash',
            occurredAt: new \DateTimeImmutable(),
        );

        $connection = $this->createMock(Connection::class);
        $connection->expects(self::once())->method('beginTransaction');
        $connection->expects(self::once())->method('executeStatement');
        $connection->expects(self::once())->method('commit');

        $this->makeStore($connection)->append('user', self::UUID, 0, [$event]);
    }

    #[Test]
    public function appendThrowsConcurrencyExceptionAndRollsBackOnConflict(): void
    {
        $event = new UserRegistered(
            aggregateId: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhash',
            occurredAt: new \DateTimeImmutable(),
        );

        $connection = $this->createMock(Connection::class);
        $connection->method('executeStatement')
            ->willThrowException(self::createStub(UniqueConstraintViolationException::class));
        $connection->expects(self::once())->method('rollBack');

        $this->expectException(ConcurrencyException::class);

        $this->makeStore($connection)->append('user', self::UUID, 0, [$event]);
    }

    #[Test]
    public function appendRollsBackAndRethrowsOnGenericException(): void
    {
        $event = new UserRegistered(
            aggregateId: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhash',
            occurredAt: new \DateTimeImmutable(),
        );

        $connection = $this->createMock(Connection::class);
        $connection->method('executeStatement')
            ->willThrowException(new \RuntimeException('DB failure'));
        $connection->expects(self::once())->method('rollBack');

        $this->expectException(\RuntimeException::class);

        $this->makeStore($connection)->append('user', self::UUID, 0, [$event]);
    }

    #[Test]
    public function loadEventsReturnsEmptyArrayWhenNoRows(): void
    {
        $connection = self::createStub(Connection::class);
        $connection->method('fetchAllAssociative')->willReturn([]);

        $store  = $this->makeStore($connection);
        $events = $store->loadEvents('user', self::UUID);

        self::assertSame([], $events);
    }

    #[Test]
    public function loadEventsReturnsDeserializedEvents(): void
    {
        $eventJson = json_encode([
            'type'         => 'user-registered',
            'aggregateId'  => self::UUID,
            'email'        => 'alice@example.com',
            'passwordHash' => '$2y$04$dummyhash',
            'occurredAt'   => '1970-01-01T00:00:00+00:00',
        ], \JSON_THROW_ON_ERROR);

        $connection = self::createStub(Connection::class);
        $connection->method('fetchAllAssociative')->willReturn([['event' => $eventJson], ['event' => $eventJson]]);

        $store  = $this->makeStore($connection);
        $events = $store->loadEvents('user', self::UUID);

        self::assertCount(2, $events);
        self::assertInstanceOf(UserRegistered::class, $events[0]);
        self::assertInstanceOf(UserRegistered::class, $events[1]);
    }

    #[Test]
    public function loadEventsPassAllParametersToFetch(): void
    {
        $connection = self::createMock(Connection::class);
        $parameters = [
            'sql'    => '',
            'params' => [],
        ];
        $connection->expects(self::once())
            ->method('fetchAllAssociative')
            ->willReturnCallback(static function (string $sql, array $params) use (&$parameters): array {
                $parameters['sql']    = $sql;
                $parameters['params'] = $params;

                return [];
            });

        $store = $this->makeStore($connection);
        $store->loadEvents('user', self::UUID);

        preg_match_all('/:([a-z_]+)/', $parameters['sql'], $matches);
        $keysInSql = $matches[1];
        sort($keysInSql);
        $keysInParams = array_keys($parameters['params']);
        sort($keysInParams);
        self::assertSame($keysInSql, $keysInParams);
    }

    #[Test]
    public function loadEventsThrowsWhenEventColumnIsNotString(): void
    {
        $connection = self::createStub(Connection::class);
        $connection->method('fetchAllAssociative')->willReturn([['event' => 42]]);

        $this->expectException(\RuntimeException::class);
        $this->expectExceptionMessage('Expected JSON string');

        $this->makeStore($connection)->loadEvents('user', self::UUID);
    }

    #[Test]
    public function loadEventsThrowsWhenEventTypeIsMissing(): void
    {
        $connection = self::createStub(Connection::class);
        $connection->method('fetchAllAssociative')->willReturn([['event' => '{"no_type":true}']]);

        $this->expectException(\RuntimeException::class);
        $this->expectExceptionMessage('Missing or invalid event type');

        $this->makeStore($connection)->loadEvents('user', self::UUID);
    }

    #[Test]
    public function loadEventsThrowsWhenEventTypeIsUnknown(): void
    {
        $connection = self::createStub(Connection::class);
        $connection->method('fetchAllAssociative')
            ->willReturn([['event' => '{"type":"UnknownEvent"}']]);

        $this->expectException(\RuntimeException::class);
        $this->expectExceptionMessage('Unknown event type');

        $this->makeStore($connection)->loadEvents('user', self::UUID);
    }
}
