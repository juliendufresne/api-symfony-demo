<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Domain\ValueObject;

use App\User\Domain\Exception\InvalidEmailException;
use App\User\Domain\ValueObject\Email;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class EmailTest extends TestCase
{
    #[Test]
    public function equalsReturnsTrueForIdenticalNormalizedValue(): void
    {
        $a = Email::from('Alice@Example.COM');
        $b = Email::from('alice@example.com');

        self::assertTrue($a->equals($b));
    }

    #[Test]
    public function equalsReturnsFalseForDifferentValue(): void
    {
        $a = Email::from('alice@example.com');
        $b = Email::from('bob@example.com');

        self::assertFalse($a->equals($b));
    }

    #[Test]
    public function toStringReturnsNormalizedLowercaseValue(): void
    {
        $email = Email::from('Alice@EXAMPLE.COM');

        self::assertSame('alice@example.com', (string) $email);
    }

    #[Test]
    public function fromThrowsOnInvalidEmailAddress(): void
    {
        $this->expectException(InvalidEmailException::class);

        Email::from('not-an-email');
    }

    #[Test]
    public function fromThrowsOnMultibyteEmailAddress(): void
    {
        $this->expectException(InvalidEmailException::class);

        Email::from('Ü@example.com');
    }

    #[Test]
    public function fromTrimsWhitespaceBeforeValidation(): void
    {
        $email = Email::from('  alice@example.com  ');

        self::assertSame('alice@example.com', $email->getValue());
    }
}
