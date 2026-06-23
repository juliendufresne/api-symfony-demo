<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Domain\ValueObject;

use App\User\Domain\ValueObject\UserId;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class UserIdTest extends TestCase
{
    #[Test]
    public function itReturnsTheValue(): void
    {
        $id = new UserId('my-uuid');

        self::assertSame('my-uuid', $id->getValue());
    }

    #[Test]
    public function itEqualsAnotherUserIdWithTheSameValue(): void
    {
        $a = new UserId('same-uuid');
        $b = new UserId('same-uuid');

        self::assertTrue($a->equals($b));
    }

    #[Test]
    public function itDoesNotEqualAUserIdWithADifferentValue(): void
    {
        $a = new UserId('foo');
        $b = new UserId('bar');

        self::assertFalse($a->equals($b));
    }

    #[Test]
    public function itCastsToString(): void
    {
        $id = new UserId('uuid-val');

        self::assertSame('uuid-val', (string) $id);
    }
}
