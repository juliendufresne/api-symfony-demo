<?php

declare(strict_types=1);

namespace App\Tests\Integration\User\Infrastructure\Doctrine;

use App\User\Domain\Aggregate\User;
use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\HashedPassword;
use App\User\Domain\ValueObject\UserId;
use App\User\Infrastructure\Doctrine\Fixture\UserFixture;
use Doctrine\ORM\EntityManagerInterface;
use Doctrine\Persistence\ManagerRegistry;
use PHPUnit\Framework\Attributes\Test;
use Symfony\Bundle\FrameworkBundle\Test\KernelTestCase;

final class DoctrineUserRepositoryIntegrationTest extends KernelTestCase
{
    private UserProjectionRepositoryInterface $repository;

    protected function setUp(): void
    {
        parent::setUp();

        self::bootKernel();

        $doctrine = static::getContainer()->get('doctrine');
        \assert($doctrine instanceof ManagerRegistry);

        $adminEm = $doctrine->getManager('admin');
        \assert($adminEm instanceof EntityManagerInterface);

        $adminEm->getConnection()->executeStatement('DELETE FROM user_projections');
        $adminEm->getConnection()->executeStatement('DELETE FROM user_events');
        $adminEm->getConnection()->executeStatement('DELETE FROM email_events');

        $fixture = static::getContainer()->get(UserFixture::class);
        \assert($fixture instanceof UserFixture);
        $fixture->load($adminEm);

        $appEm = $doctrine->getManager('default');
        \assert($appEm instanceof EntityManagerInterface);
        $appEm->clear();

        $this->repository = static::getContainer()->get(UserProjectionRepositoryInterface::class);
    }

    #[Test]
    public function itFindsAliceById(): void
    {
        $projection = $this->repository->findById(new UserId(UserFixture::UUID_ALICE));

        self::assertInstanceOf(UserProjection::class, $projection);
        self::assertSame(UserFixture::UUID_ALICE, $projection->id);
        self::assertSame('alice@example.com', $projection->email);
    }

    #[Test]
    public function itReturnsNullForUnknownId(): void
    {
        $projection = $this->repository->findById(new UserId('00000000-0000-7000-8000-000000000099'));

        self::assertNull($projection);
    }

    #[Test]
    public function itFindsAliceByEmail(): void
    {
        $projection = $this->repository->findByEmail(Email::from('alice@example.com'));

        self::assertInstanceOf(UserProjection::class, $projection);
        self::assertSame(UserFixture::UUID_ALICE, $projection->id);
    }

    #[Test]
    public function itCountsAllProjections(): void
    {
        self::assertSame(2, $this->repository->count());
    }

    #[Test]
    public function itFindsPaginatedProjections(): void
    {
        $projections = $this->repository->findPaginated(1, 10);

        self::assertCount(2, $projections);
        self::assertContainsOnlyInstancesOf(UserProjection::class, $projections);
    }

    #[Test]
    public function itUpsertsANewProjection(): void
    {
        $newId = '00000000-0000-7000-8000-000000000003';
        $user  = User::register(
            new UserId($newId),
            Email::from('carol@example.com'),
            HashedPassword::fromHash('$2y$04$dummyhash'),
        );

        $this->repository->upsert(UserProjection::fromAggregate($user));

        $doctrine = static::getContainer()->get('doctrine');
        \assert($doctrine instanceof ManagerRegistry);
        $appEm = $doctrine->getManager('default');
        \assert($appEm instanceof EntityManagerInterface);
        $appEm->clear();

        $found = $this->repository->findById(new UserId($newId));

        self::assertInstanceOf(UserProjection::class, $found);
        self::assertSame($newId, $found->id);
        self::assertSame('carol@example.com', $found->email);
        self::assertSame(3, $this->repository->count());
    }

    #[Test]
    public function itReturnsPaginatedProjectionsForPageTwo(): void
    {
        $projections = $this->repository->findPaginated(2, 1);

        self::assertCount(1, $projections);
    }
}
