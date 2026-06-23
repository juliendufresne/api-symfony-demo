<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Domain\ReadModel;

use App\User\Domain\Aggregate\User;
use App\User\Domain\ReadModel\UserProjection;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\HashedPassword;
use App\User\Domain\ValueObject\UserId;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class UserProjectionTest extends TestCase
{
    private const UUID = '00000000-0000-7000-8000-000000000001';

    #[Test]
    public function fromAggregatePopulatesAllFieldsFromUser(): void
    {
        $user = User::register(
            new UserId(self::UUID),
            Email::from('alice@example.com'),
            HashedPassword::fromHash('$2y$04$dummyhashfortest'),
        );

        $projection = UserProjection::fromAggregate($user);

        self::assertSame(self::UUID, $projection->id);
        self::assertSame('alice@example.com', $projection->email);
        self::assertSame('$2y$04$dummyhashfortest', $projection->passwordHash);
    }
}
