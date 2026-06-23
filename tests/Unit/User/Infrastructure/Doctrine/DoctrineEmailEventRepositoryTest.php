<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Infrastructure\Doctrine;

use App\SharedKernel\Application\EventStore\EventStoreInterface;
use App\User\Domain\Aggregate\Email;
use App\User\Domain\Event\EmailReserved;
use App\User\Domain\ValueObject\Email as EmailValue;
use App\User\Domain\ValueObject\UserId;
use App\User\Infrastructure\Doctrine\DoctrineEmailEventRepository;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class DoctrineEmailEventRepositoryTest extends TestCase
{
    private const EMAIL   = 'alice@example.com';
    private const USER_ID = '00000000-0000-7000-8000-000000000001';

    private function makeRepo(EventStoreInterface $eventStore): DoctrineEmailEventRepository
    {
        return new DoctrineEmailEventRepository($eventStore);
    }

    #[Test]
    public function loadReturnsFreshAggregateWhenNoRowsExist(): void
    {
        $eventStore = self::createStub(EventStoreInterface::class);
        $eventStore->method('loadEvents')->willReturn([]);

        $email = $this->makeRepo($eventStore)->load(EmailValue::from(self::EMAIL));

        self::assertSame(0, $email->version);
        self::assertSame([], $email->pullPendingEvents());
    }

    #[Test]
    public function loadCallsEventStoreWithCorrectArguments(): void
    {
        $eventStore = $this->createMock(EventStoreInterface::class);
        $eventStore->expects(self::once())
            ->method('loadEvents')
            ->with('email', self::EMAIL)
            ->willReturn([]);

        $this->makeRepo($eventStore)->load(EmailValue::from(self::EMAIL));
    }

    #[Test]
    public function loadReturnsFreshAggregateWithCorrectEmailWhenNoRowsExist(): void
    {
        $eventStore = self::createStub(EventStoreInterface::class);
        $eventStore->method('loadEvents')->willReturn([]);

        $email = $this->makeRepo($eventStore)->load(EmailValue::from(self::EMAIL));

        self::assertSame(self::EMAIL, $email->email->getValue());
    }

    #[Test]
    public function loadReturnsReconstitutedAggregateFromStoredEvents(): void
    {
        $event = new EmailReserved(
            aggregateId: self::EMAIL,
            userId: self::USER_ID,
            reservedUntil: new \DateTimeImmutable('+30 seconds'),
            occurredAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );

        $eventStore = self::createStub(EventStoreInterface::class);
        $eventStore->method('loadEvents')->willReturn([$event]);

        $email = $this->makeRepo($eventStore)->load(EmailValue::from(self::EMAIL));

        self::assertSame(1, $email->version);
        self::assertSame(self::EMAIL, $email->email->getValue());
    }

    #[Test]
    public function saveDoesNothingWhenAggregateHasNoPendingEvents(): void
    {
        $eventStore = $this->createMock(EventStoreInterface::class);
        $eventStore->expects(self::never())->method('append');

        $this->makeRepo($eventStore)->save(Email::create(EmailValue::from(self::EMAIL)));
    }

    #[Test]
    public function saveInsertsEventsAndUpdatesAggregateVersion(): void
    {
        $eventStore = self::createStub(EventStoreInterface::class);

        $email = Email::create(EmailValue::from(self::EMAIL));
        $email->reserve(new UserId(self::USER_ID));

        self::assertSame(0, $email->version);

        $this->makeRepo($eventStore)->save($email);

        self::assertSame(1, $email->version);
    }

    #[Test]
    public function saveCallsEventStoreWithCorrectArguments(): void
    {
        $eventStore = $this->createMock(EventStoreInterface::class);
        $eventStore->expects(self::once())
            ->method('append')
            ->with('email', self::EMAIL, 0, self::anything());

        $email = Email::create(EmailValue::from(self::EMAIL));
        $email->reserve(new UserId(self::USER_ID));

        $this->makeRepo($eventStore)->save($email);
    }

    #[Test]
    public function saveSkipsInsertAndLeavesVersionUnchangedWhenNoPendingEvents(): void
    {
        $eventStore = $this->createMock(EventStoreInterface::class);
        $eventStore->expects(self::never())->method('append');

        $email = Email::create(EmailValue::from(self::EMAIL));

        $this->makeRepo($eventStore)->save($email);

        self::assertSame(0, $email->version);
    }
}
