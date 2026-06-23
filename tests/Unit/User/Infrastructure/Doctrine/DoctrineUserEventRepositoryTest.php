<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Infrastructure\Doctrine;

use App\SharedKernel\Application\EventStore\EventStoreInterface;
use App\User\Domain\Aggregate\User;
use App\User\Domain\Event\UserRegistered;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\HashedPassword;
use App\User\Domain\ValueObject\UserId;
use App\User\Infrastructure\Doctrine\DoctrineUserEventRepository;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class DoctrineUserEventRepositoryTest extends TestCase
{
    private const UUID = '00000000-0000-7000-8000-000000000001';

    private function makeUser(): User
    {
        return User::register(
            new UserId(self::UUID),
            Email::from('alice@example.com'),
            HashedPassword::fromHash('$2y$04$dummyhashfortest'),
        );
    }

    #[Test]
    public function saveDoesNothingWhenUserHasNoPendingEvents(): void
    {
        $user = $this->makeUser();
        $user->pullPendingEvents();

        $eventStore = $this->createMock(EventStoreInterface::class);
        $eventStore->expects(self::never())->method('append');

        $repo = new DoctrineUserEventRepository($eventStore);
        $repo->save($user);
    }

    #[Test]
    public function saveCallsAppendWithCorrectArguments(): void
    {
        $user = $this->makeUser();

        $eventStore = $this->createMock(EventStoreInterface::class);
        $eventStore->expects(self::once())
            ->method('append')
            ->with('user', self::UUID, 0, self::isArray());

        $repo = new DoctrineUserEventRepository($eventStore);
        $repo->save($user);
    }

    #[Test]
    public function saveAdvancesAggregateVersionByEventCount(): void
    {
        $user = $this->makeUser();

        self::assertSame(0, $user->version);

        $eventStore = $this->createMock(EventStoreInterface::class);
        $eventStore->expects(self::once())->method('append');

        $repo = new DoctrineUserEventRepository($eventStore);
        $repo->save($user);

        self::assertSame(1, $user->version);
    }

    #[Test]
    public function findByIdReturnsNullWhenNoEventsExist(): void
    {
        $eventStore = self::createStub(EventStoreInterface::class);
        $eventStore->method('loadEvents')->willReturn([]);

        $repo   = new DoctrineUserEventRepository($eventStore);
        $result = $repo->findById(new UserId(self::UUID));

        self::assertNull($result);
    }

    #[Test]
    public function findByIdReturnsReconstitutedUserWhenEventsExist(): void
    {
        $event = new UserRegistered(
            aggregateId: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhashfortest',
            occurredAt: new \DateTimeImmutable(),
        );

        $eventStore = self::createStub(EventStoreInterface::class);
        $eventStore->method('loadEvents')->willReturn([$event]);

        $repo = new DoctrineUserEventRepository($eventStore);
        $user = $repo->findById(new UserId(self::UUID));

        self::assertNotNull($user);
        self::assertSame(self::UUID, $user->id->getValue());
        self::assertSame('alice@example.com', $user->email->getValue());
    }
}
