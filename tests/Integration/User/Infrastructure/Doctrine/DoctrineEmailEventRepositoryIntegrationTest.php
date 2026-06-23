<?php

declare(strict_types=1);

namespace App\Tests\Integration\User\Infrastructure\Doctrine;

use App\SharedKernel\Domain\Exception\ConcurrencyException;
use App\User\Domain\Aggregate\Email as EmailAggregate;
use App\User\Domain\Repository\EmailEventRepositoryInterface;
use App\User\Domain\ValueObject\Email as EmailValue;
use App\User\Domain\ValueObject\UserId;
use Doctrine\ORM\EntityManagerInterface;
use Doctrine\Persistence\ManagerRegistry;
use PHPUnit\Framework\Attributes\Test;
use Symfony\Bundle\FrameworkBundle\Test\KernelTestCase;

final class DoctrineEmailEventRepositoryIntegrationTest extends KernelTestCase
{
    private EmailEventRepositoryInterface $repository;

    protected function setUp(): void
    {
        parent::setUp();

        self::bootKernel();

        $doctrine = static::getContainer()->get('doctrine');
        \assert($doctrine instanceof ManagerRegistry);

        $adminEm = $doctrine->getManager('admin');
        \assert($adminEm instanceof EntityManagerInterface);
        $adminEm->getConnection()->executeStatement('DELETE FROM email_events');

        $this->repository = static::getContainer()->get(EmailEventRepositoryInterface::class);
    }

    #[Test]
    public function loadReturnsFreshAggregateWhenNoEventsExist(): void
    {
        $email = $this->repository->load(EmailValue::from('new@example.com'));

        self::assertSame(0, $email->version);
        self::assertSame([], $email->pullPendingEvents());
    }

    #[Test]
    public function saveAndLoadRoundTripPreservesReservedState(): void
    {
        $emailValue = EmailValue::from('alice@example.com');
        $userId     = new UserId('00000000-0000-7000-8000-000000000001');

        $email = $this->repository->load($emailValue);
        $email->reserve($userId);
        $this->repository->save($email);

        $reloaded = $this->repository->load($emailValue);

        self::assertSame(1, $reloaded->version);
        self::assertSame('alice@example.com', $reloaded->email->getValue());
    }

    #[Test]
    public function saveUpdatesInMemoryVersionAfterPersist(): void
    {
        $emailValue = EmailValue::from('bob@example.com');
        $userId     = new UserId('00000000-0000-7000-8000-000000000002');

        $email = $this->repository->load($emailValue);
        $email->reserve($userId);
        $this->repository->save($email);

        self::assertSame(1, $email->version);

        $email->claim($userId);
        $this->repository->save($email);

        self::assertSame(2, $email->version);
    }

    #[Test]
    public function saveThrowsConcurrencyExceptionOnVersionConflict(): void
    {
        $emailValue = EmailValue::from('conflict@example.com');
        $userId     = new UserId('00000000-0000-7000-8000-000000000003');

        $first = $this->repository->load($emailValue);
        $first->reserve($userId);
        $this->repository->save($first);

        $second = EmailAggregate::create($emailValue);
        $second->reserve($userId);

        $this->expectException(ConcurrencyException::class);

        $this->repository->save($second);
    }

    #[Test]
    public function saveAndLoadRoundTripPreservesReleasedState(): void
    {
        $emailValue = EmailValue::from('carol@example.com');
        $userId     = new UserId('00000000-0000-7000-8000-000000000004');

        $email = $this->repository->load($emailValue);
        $email->reserve($userId);
        $this->repository->save($email);

        $email->release($userId);
        $this->repository->save($email);

        $reloaded = $this->repository->load($emailValue);

        self::assertSame(2, $reloaded->version);
        $reloaded->reserve(new UserId('00000000-0000-7000-8000-000000000005'));
        self::assertCount(1, $reloaded->pullPendingEvents());
    }
}
