<?php

declare(strict_types=1);

namespace App\User\Infrastructure\Security;

use App\User\Infrastructure\Doctrine\UserProjectionOrmEntity;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\Security\Core\Exception\UnsupportedUserException;
use Symfony\Component\Security\Core\Exception\UserNotFoundException;
use Symfony\Component\Security\Core\User\UserInterface;
use Symfony\Component\Security\Core\User\UserProviderInterface;

/**
 * @implements UserProviderInterface<UserProjectionOrmEntity>
 */
final readonly class UserProjectionProvider implements UserProviderInterface
{
    public function __construct(private EntityManagerInterface $entityManager)
    {
    }

    public function loadUserByIdentifier(string $identifier): UserInterface
    {
        /** @var UserProjectionOrmEntity|null $orm */
        $orm = $this->entityManager->createQueryBuilder()
            ->select('u')
            ->from(UserProjectionOrmEntity::class, 'u')
            ->where('u.email = :email')
            ->setParameter('email', $identifier)
            ->getQuery()
            ->getOneOrNullResult();

        if (null === $orm) {
            throw new UserNotFoundException(\sprintf('User "%s" not found.', $identifier));
        }

        return $orm;
    }

    public function refreshUser(UserInterface $user): UserInterface
    {
        if (!$user instanceof UserProjectionOrmEntity) {
            throw new UnsupportedUserException(\sprintf('Invalid user class "%s".', $user::class));
        }

        return $this->loadUserByIdentifier($user->getUserIdentifier());
    }

    public function supportsClass(string $class): bool
    {
        return UserProjectionOrmEntity::class === $class;
    }
}
