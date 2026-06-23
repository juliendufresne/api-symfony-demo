<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Infrastructure\Doctrine;

use App\User\Infrastructure\Doctrine\UserProjectionOrmEntity;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\Uid\Uuid;

final class UserProjectionOrmEntityTest extends TestCase
{
    private function makeEntity(): UserProjectionOrmEntity
    {
        $entity               = new UserProjectionOrmEntity();
        $entity->id           = Uuid::fromString('00000000-0000-7000-8000-000000000001');
        $entity->email        = 'alice@example.com';
        $entity->passwordHash = '$2y$04$dummyhashfortest';
        $entity->createdAt    = new \DateTimeImmutable('1970-01-01T00:00:00+00:00');

        return $entity;
    }

    #[Test]
    public function getUserIdentifierReturnsEmail(): void
    {
        self::assertSame('alice@example.com', $this->makeEntity()->getUserIdentifier());
    }

    #[Test]
    public function getPasswordReturnsPasswordHash(): void
    {
        self::assertSame('$2y$04$dummyhashfortest', $this->makeEntity()->getPassword());
    }

    #[Test]
    public function getRolesReturnsRoleUser(): void
    {
        self::assertSame(['ROLE_USER'], $this->makeEntity()->getRoles());
    }

    #[Test]
    public function eraseCredentialsReturnsVoid(): void
    {
        $this->makeEntity()->eraseCredentials();
        $this->addToAssertionCount(1);
    }
}
