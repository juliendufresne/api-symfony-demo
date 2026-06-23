<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Application\Query\GetUser;

use App\User\Application\Query\GetUser\GetUserQuery;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class GetUserQueryTest extends TestCase
{
    #[Test]
    public function itExposesTheId(): void
    {
        $query = new GetUserQuery('00000000-0000-7000-8000-000000000001');

        self::assertSame('00000000-0000-7000-8000-000000000001', $query->id);
    }
}
