<?php

declare(strict_types=1);

namespace App\Tests\Functional\User;

use App\User\Infrastructure\Doctrine\Fixture\UserFixture;
use App\User\Infrastructure\Doctrine\UserProjectionOrmEntity;
use Doctrine\ORM\EntityManagerInterface;
use Doctrine\Persistence\ManagerRegistry;
use Symfony\Bundle\FrameworkBundle\KernelBrowser;
use Symfony\Bundle\FrameworkBundle\Test\WebTestCase;
use Symfony\Component\Uid\Uuid;

abstract class AuthenticatedWebTestCase extends WebTestCase
{
    protected static KernelBrowser $client;

    protected function setUp(): void
    {
        parent::setUp();

        self::$client = static::createClient();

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
    }

    protected function loginAsAlice(): void
    {
        $orm               = new UserProjectionOrmEntity();
        $orm->id           = Uuid::fromString(UserFixture::UUID_ALICE);
        $orm->email        = 'alice@example.com';
        $orm->passwordHash = '';
        $orm->createdAt    = new \DateTimeImmutable('1970-01-01T00:00:00+00:00');

        self::$client->loginUser($orm);
    }

    protected function loginAsBob(): void
    {
        $orm               = new UserProjectionOrmEntity();
        $orm->id           = Uuid::fromString(UserFixture::UUID_BOB);
        $orm->email        = 'bob@example.com';
        $orm->passwordHash = '';
        $orm->createdAt    = new \DateTimeImmutable('1970-01-01T00:00:00+00:00');

        self::$client->loginUser($orm);
    }
}
