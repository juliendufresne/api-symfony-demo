<?php

declare(strict_types=1);

namespace App\User\Infrastructure\Doctrine\Fixture;

use App\User\Domain\Aggregate\Email as EmailAggregate;
use App\User\Domain\Aggregate\User;
use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\Repository\EmailEventRepositoryInterface;
use App\User\Domain\Repository\UserEventRepositoryInterface;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\HashedPassword;
use App\User\Domain\ValueObject\UserId;
use Doctrine\Bundle\FixturesBundle\Fixture;
use Doctrine\Persistence\ObjectManager;

final class UserFixture extends Fixture
{
    /** Fixed UUIDs — never change these; tests reference them by constant. */
    public const string UUID_ALICE = '00000000-0000-7000-8000-000000000001';
    public const string UUID_BOB   = '00000000-0000-7000-8000-000000000002';

    /** @var list<array{id: string, email: string, password: string}> */
    private const array FIXTURES = [
        ['id' => self::UUID_ALICE, 'email' => 'alice@example.com', 'password' => 'alice_password'],
        ['id' => self::UUID_BOB,   'email' => 'bob@example.com',   'password' => 'bob_password'],
    ];

    public function __construct(
        private readonly UserEventRepositoryInterface $userEventRepository,
        private readonly EmailEventRepositoryInterface $emailEventRepository,
        private readonly UserProjectionRepositoryInterface $projectionRepository,
    ) {
    }

    public function load(ObjectManager $manager): void
    {
        foreach (self::FIXTURES as ['id' => $id, 'email' => $emailStr, 'password' => $password]) {
            $emailValue = Email::from($emailStr);
            $userId     = new UserId($id);

            $emailAgg = EmailAggregate::create($emailValue);
            $emailAgg->reserve($userId);
            $emailAgg->claim($userId);
            $this->emailEventRepository->save($emailAgg);

            $user = User::register($userId, $emailValue, HashedPassword::hash($password));
            $this->userEventRepository->save($user);

            $this->projectionRepository->upsert(UserProjection::fromAggregate($user));
        }
    }
}
