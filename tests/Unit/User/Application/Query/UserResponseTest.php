<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Application\Query;

use App\User\Application\Query\UserResponse;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class UserResponseTest extends TestCase
{
    #[Test]
    public function itExposesPublicProperties(): void
    {
        $createdAt = new \DateTimeImmutable('1970-01-01T00:00:00+00:00');
        $response  = new UserResponse(
            id: '00000000-0000-7000-8000-000000000001',
            email: 'alice@example.com',
            createdAt: $createdAt,
        );

        self::assertSame('00000000-0000-7000-8000-000000000001', $response->id);
        self::assertSame('alice@example.com', $response->email);
        self::assertSame($createdAt, $response->createdAt);
    }
}
