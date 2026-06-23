<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Application\EventProjection;

use App\SharedKernel\Application\EventStore\EventStoreInterface;
use App\User\Application\EventProjection\UpdateUserProjectionHandler;
use App\User\Application\EventProjection\UpdateUserProjectionMessage;
use App\User\Domain\Event\UserRegistered;
use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class UpdateUserProjectionHandlerTest extends TestCase
{
    private const UUID = '00000000-0000-7000-8000-000000000001';

    #[Test]
    public function itReconstitutesUserAndUpsertsProjection(): void
    {
        $event = new UserRegistered(
            aggregateId: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhashfortest',
            occurredAt: new \DateTimeImmutable(),
        );

        $eventStore = self::createStub(EventStoreInterface::class);
        $eventStore->method('loadEvents')->willReturn([$event]);

        $projectionRepository = $this->createMock(UserProjectionRepositoryInterface::class);
        $projectionRepository->expects(self::once())
            ->method('upsert')
            ->with(self::isInstanceOf(UserProjection::class));

        $handler = new UpdateUserProjectionHandler($eventStore, $projectionRepository);
        ($handler)(new UpdateUserProjectionMessage(self::UUID));
    }

    #[Test]
    public function itDoesNothingWhenNoEventsExist(): void
    {
        $eventStore = self::createStub(EventStoreInterface::class);
        $eventStore->method('loadEvents')->willReturn([]);

        $projectionRepository = $this->createMock(UserProjectionRepositoryInterface::class);
        $projectionRepository->expects(self::never())->method('upsert');

        $handler = new UpdateUserProjectionHandler($eventStore, $projectionRepository);
        ($handler)(new UpdateUserProjectionMessage(self::UUID));
    }
}
