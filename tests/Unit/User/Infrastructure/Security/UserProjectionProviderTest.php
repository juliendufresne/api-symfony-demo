<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Infrastructure\Security;

use App\User\Infrastructure\Doctrine\UserProjectionOrmEntity;
use App\User\Infrastructure\Security\UserProjectionProvider;
use Doctrine\ORM\EntityManagerInterface;
use Doctrine\ORM\Query;
use Doctrine\ORM\QueryBuilder;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\Security\Core\Exception\UnsupportedUserException;
use Symfony\Component\Security\Core\Exception\UserNotFoundException;
use Symfony\Component\Uid\Uuid;

final class UserProjectionProviderTest extends TestCase
{
    private function makeOrmEntity(string $email = 'alice@example.com'): UserProjectionOrmEntity
    {
        $entity               = new UserProjectionOrmEntity();
        $entity->id           = Uuid::fromString('00000000-0000-7000-8000-000000000001');
        $entity->email        = $email;
        $entity->passwordHash = '$2y$04$dummyhashfortest';
        $entity->createdAt    = new \DateTimeImmutable();

        return $entity;
    }

    private function makeEntityManagerReturning(?UserProjectionOrmEntity $result): EntityManagerInterface
    {
        $query = self::createStub(Query::class);
        $query->method('getOneOrNullResult')->willReturn($result);

        $qb = self::createStub(QueryBuilder::class);
        $qb->method('select')->willReturnSelf();
        $qb->method('from')->willReturnSelf();
        $qb->method('where')->willReturnSelf();
        $qb->method('setParameter')->willReturnSelf();
        $qb->method('getQuery')->willReturn($query);

        $em = self::createStub(EntityManagerInterface::class);
        $em->method('createQueryBuilder')->willReturn($qb);

        return $em;
    }

    #[Test]
    public function loadUserByIdentifierReturnsOrmEntityWhenFound(): void
    {
        $entity   = $this->makeOrmEntity();
        $provider = new UserProjectionProvider($this->makeEntityManagerReturning($entity));

        $result = $provider->loadUserByIdentifier('alice@example.com');

        self::assertSame($entity, $result);
    }

    #[Test]
    public function loadUserByIdentifierThrowsWhenUserNotFound(): void
    {
        $provider = new UserProjectionProvider($this->makeEntityManagerReturning(null));

        $this->expectException(UserNotFoundException::class);

        $provider->loadUserByIdentifier('unknown@example.com');
    }

    #[Test]
    public function refreshUserReturnsRefreshedOrmEntity(): void
    {
        $entity   = $this->makeOrmEntity();
        $provider = new UserProjectionProvider($this->makeEntityManagerReturning($entity));

        $result = $provider->refreshUser($entity);

        self::assertSame($entity, $result);
    }

    #[Test]
    public function refreshUserThrowsForUnsupportedClass(): void
    {
        $em       = self::createStub(EntityManagerInterface::class);
        $provider = new UserProjectionProvider($em);

        $unsupported = self::createStub(\Symfony\Component\Security\Core\User\UserInterface::class);

        $this->expectException(UnsupportedUserException::class);

        $provider->refreshUser($unsupported);
    }

    #[Test]
    public function supportsClassReturnsTrueForOrmEntityClass(): void
    {
        $em       = self::createStub(EntityManagerInterface::class);
        $provider = new UserProjectionProvider($em);

        self::assertTrue($provider->supportsClass(UserProjectionOrmEntity::class));
    }

    #[Test]
    public function supportsClassReturnsFalseForOtherClass(): void
    {
        $em       = self::createStub(EntityManagerInterface::class);
        $provider = new UserProjectionProvider($em);

        self::assertFalse($provider->supportsClass(\stdClass::class));
    }
}
