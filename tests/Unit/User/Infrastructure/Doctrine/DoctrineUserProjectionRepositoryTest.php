<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Infrastructure\Doctrine;

use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\UserId;
use App\User\Infrastructure\Doctrine\DoctrineUserProjectionRepository;
use App\User\Infrastructure\Doctrine\UserProjectionMapper;
use App\User\Infrastructure\Doctrine\UserProjectionOrmEntity;
use Doctrine\ORM\EntityManagerInterface;
use Doctrine\ORM\Query;
use Doctrine\ORM\QueryBuilder;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\Uid\Uuid;

final class DoctrineUserProjectionRepositoryTest extends TestCase
{
    private const UUID = '00000000-0000-7000-8000-000000000001';

    private function makeOrmEntity(): UserProjectionOrmEntity
    {
        $orm               = new UserProjectionOrmEntity();
        $orm->id           = Uuid::fromString(self::UUID);
        $orm->email        = 'alice@example.com';
        $orm->passwordHash = '$2y$04$dummyhashfortest';
        $orm->createdAt    = new \DateTimeImmutable('1970-01-01T00:00:00+00:00');

        return $orm;
    }

    private function makeProjection(): UserProjection
    {
        return new UserProjection(
            id: self::UUID,
            email: 'alice@example.com',
            passwordHash: '$2y$04$dummyhashfortest',
            createdAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );
    }

    /** @param Query<mixed, mixed> $query */
    private function makeQueryBuilder(Query $query): QueryBuilder
    {
        $qb = self::createStub(QueryBuilder::class);
        $qb->method('select')->willReturnSelf();
        $qb->method('from')->willReturnSelf();
        $qb->method('where')->willReturnSelf();
        $qb->method('setParameter')->willReturnSelf();
        $qb->method('orderBy')->willReturnSelf();
        $qb->method('setFirstResult')->willReturnSelf();
        $qb->method('setMaxResults')->willReturnSelf();
        $qb->method('getQuery')->willReturn($query);

        return $qb;
    }

    #[Test]
    public function findByIdReturnsProjectionWhenEntityFound(): void
    {
        $orm = $this->makeOrmEntity();

        $em = self::createStub(EntityManagerInterface::class);
        $em->method('find')->willReturn($orm);

        $repo   = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $result = $repo->findById(new UserId(self::UUID));

        self::assertNotNull($result);
        self::assertSame(self::UUID, $result->id);
        self::assertSame('alice@example.com', $result->email);
    }

    #[Test]
    public function findByIdReturnsNullWhenEntityNotFound(): void
    {
        $em = self::createStub(EntityManagerInterface::class);
        $em->method('find')->willReturn(null);

        $repo   = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $result = $repo->findById(new UserId(self::UUID));

        self::assertNull($result);
    }

    #[Test]
    public function findByEmailReturnsProjectionWhenFound(): void
    {
        $orm   = $this->makeOrmEntity();
        $query = self::createStub(Query::class);
        $query->method('getOneOrNullResult')->willReturn($orm);

        $em = self::createStub(EntityManagerInterface::class);
        $em->method('createQueryBuilder')->willReturn($this->makeQueryBuilder($query));

        $repo   = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $result = $repo->findByEmail(Email::from('alice@example.com'));

        self::assertNotNull($result);
        self::assertSame('alice@example.com', $result->email);
    }

    #[Test]
    public function findByEmailReturnsNullWhenNotFound(): void
    {
        $query = self::createStub(Query::class);
        $query->method('getOneOrNullResult')->willReturn(null);

        $em = self::createStub(EntityManagerInterface::class);
        $em->method('createQueryBuilder')->willReturn($this->makeQueryBuilder($query));

        $repo   = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $result = $repo->findByEmail(Email::from('unknown@example.com'));

        self::assertNull($result);
    }

    #[Test]
    public function findPaginatedReturnsListOfProjections(): void
    {
        $orm   = $this->makeOrmEntity();
        $query = self::createStub(Query::class);
        $query->method('getResult')->willReturn([$orm]);

        $em = self::createStub(EntityManagerInterface::class);
        $em->method('createQueryBuilder')->willReturn($this->makeQueryBuilder($query));

        $repo   = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $result = $repo->findPaginated(1, 10);

        self::assertCount(1, $result);
        self::assertSame('alice@example.com', $result[0]->email);
    }

    #[Test]
    public function findPaginatedSetsFirstResultBasedOnPage(): void
    {
        $query = self::createStub(Query::class);
        $query->method('getResult')->willReturn([]);

        $qb = $this->createMock(QueryBuilder::class);
        $qb->method('select')->willReturnSelf();
        $qb->method('from')->willReturnSelf();
        $qb->method('orderBy')->willReturnSelf();
        $qb->expects(self::once())->method('setFirstResult')->with(20)->willReturnSelf();
        $qb->method('setMaxResults')->willReturnSelf();
        $qb->method('getQuery')->willReturn($query);

        $em = self::createStub(EntityManagerInterface::class);
        $em->method('createQueryBuilder')->willReturn($qb);

        $repo = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $repo->findPaginated(3, 10); // offset = (3 - 1) * 10 = 20
    }

    #[Test]
    public function findPaginatedReturnsAllProjectionsWhenMultipleEntitiesFound(): void
    {
        $orm1 = $this->makeOrmEntity();

        $orm2               = new UserProjectionOrmEntity();
        $orm2->id           = Uuid::fromString('00000000-0000-7000-8000-000000000002');
        $orm2->email        = 'bob@example.com';
        $orm2->passwordHash = '$2y$04$dummyhashfortest';
        $orm2->createdAt    = new \DateTimeImmutable('1970-01-01T00:00:00+00:00');

        $query = self::createStub(Query::class);
        $query->method('getResult')->willReturn([$orm1, $orm2]);

        $em = self::createStub(EntityManagerInterface::class);
        $em->method('createQueryBuilder')->willReturn($this->makeQueryBuilder($query));

        $repo   = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $result = $repo->findPaginated(1, 10);

        self::assertCount(2, $result);
        self::assertSame('alice@example.com', $result[0]->email);
        self::assertSame('bob@example.com', $result[1]->email);
    }

    #[Test]
    public function countReturnsIntegerCount(): void
    {
        $query = self::createStub(Query::class);
        $query->method('getSingleScalarResult')->willReturn('3');

        $em = self::createStub(EntityManagerInterface::class);
        $em->method('createQueryBuilder')->willReturn($this->makeQueryBuilder($query));

        $repo   = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $result = $repo->count();

        self::assertSame(3, $result);
    }

    #[Test]
    public function upsertNewEntityPersistsAndFlushes(): void
    {
        $proj = $this->makeProjection();

        $em = $this->createMock(EntityManagerInterface::class);
        $em->method('find')->willReturn(null);
        $em->expects(self::once())->method('persist');
        $em->expects(self::once())->method('flush');

        $repo = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $repo->upsert($proj);
    }

    #[Test]
    public function upsertExistingEntityUpdatesWithoutPersistAndFlushes(): void
    {
        $existing = $this->makeOrmEntity();
        $proj     = $this->makeProjection();

        $em = $this->createMock(EntityManagerInterface::class);
        $em->method('find')->willReturn($existing);
        $em->expects(self::never())->method('persist');
        $em->expects(self::once())->method('flush');

        $repo = new DoctrineUserProjectionRepository($em, new UserProjectionMapper());
        $repo->upsert($proj);
    }
}
