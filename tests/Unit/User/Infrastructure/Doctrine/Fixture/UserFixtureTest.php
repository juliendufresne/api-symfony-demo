<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Infrastructure\Doctrine\Fixture;

use App\SharedKernel\Domain\DomainEvent;
use App\User\Domain\Aggregate\Email as EmailAggregate;
use App\User\Domain\Repository\EmailEventRepositoryInterface;
use App\User\Domain\Repository\UserEventRepositoryInterface;
use App\User\Domain\Repository\UserProjectionRepositoryInterface;
use App\User\Infrastructure\Doctrine\Fixture\UserFixture;
use Doctrine\Persistence\ObjectManager;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class UserFixtureTest extends TestCase
{
    #[Test]
    public function loadSavesEmailAndUserAggregatesForEachFixtureEntry(): void
    {
        $emailRepository = $this->createMock(EmailEventRepositoryInterface::class);
        $emailRepository->expects(self::exactly(2))
            ->method('save')
            ->with(self::callback(static function (EmailAggregate $email): bool {
                $types = array_map(
                    static fn (DomainEvent $e) => $e->eventType(),
                    $email->pullPendingEvents(),
                );

                return \in_array('email-reserved', $types, true)
                    && \in_array('email-claimed', $types, true);
            }));

        $userRepository = $this->createMock(UserEventRepositoryInterface::class);
        $userRepository->expects(self::exactly(2))->method('save');

        $projectionRepository = $this->createMock(UserProjectionRepositoryInterface::class);
        $projectionRepository->expects(self::exactly(2))->method('upsert');

        $fixture = new UserFixture($userRepository, $emailRepository, $projectionRepository);
        $fixture->load(self::createStub(ObjectManager::class));
    }
}
