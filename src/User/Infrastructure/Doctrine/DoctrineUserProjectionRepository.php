<?php

declare(strict_types=1);

namespace App\User\Infrastructure\Doctrine;

use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\UserId;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\Uid\Uuid;

final readonly class DoctrineUserProjectionRepository implements UserProjectionRepositoryInterface
{
    public function __construct(
        private EntityManagerInterface $entityManager,
        private UserProjectionMapper $mapper,
    ) {
    }

    public function findById(UserId $id): ?UserProjection
    {
        $orm = $this->entityManager->find(
            UserProjectionOrmEntity::class,
            Uuid::fromString($id->getValue()),
        );

        return null !== $orm ? $this->mapper->toReadModel($orm) : null;
    }

    public function findByEmail(Email $email): ?UserProjection
    {
        /** @var UserProjectionOrmEntity|null $orm */
        $orm = $this->entityManager->createQueryBuilder()
            ->select('u')
            ->from(UserProjectionOrmEntity::class, 'u')
            ->where('u.email = :email')
            ->setParameter('email', $email->getValue())
            ->getQuery()
            ->getOneOrNullResult();

        return null !== $orm ? $this->mapper->toReadModel($orm) : null;
    }

    /** @return list<UserProjection> */
    public function findPaginated(int $page, int $perPage): array
    {
        /** @var list<UserProjectionOrmEntity> $ormEntities */
        $ormEntities = $this->entityManager->createQueryBuilder()
            ->select('u')
            ->from(UserProjectionOrmEntity::class, 'u')
            ->orderBy('u.createdAt', 'DESC')
            ->setFirstResult(($page - 1) * $perPage)
            ->setMaxResults($perPage)
            ->getQuery()
            ->getResult();

        $projections = [];

        foreach ($ormEntities as $orm) {
            $projections[] = $this->mapper->toReadModel($orm);
        }

        return $projections;
    }

    public function count(): int
    {
        return (int) $this->entityManager->createQueryBuilder()
            ->select('COUNT(u.id)')
            ->from(UserProjectionOrmEntity::class, 'u')
            ->getQuery()
            ->getSingleScalarResult();
    }

    public function upsert(UserProjection $projection): void
    {
        $uuid     = Uuid::fromString($projection->id);
        $existing = $this->entityManager->find(UserProjectionOrmEntity::class, $uuid);
        $orm      = $this->mapper->toOrm($projection, $existing);

        if (null === $existing) {
            $this->entityManager->persist($orm);
        }

        $this->entityManager->flush();
    }
}
