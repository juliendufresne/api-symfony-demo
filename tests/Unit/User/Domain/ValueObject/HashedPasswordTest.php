<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Domain\ValueObject;

use App\User\Domain\ValueObject\HashedPassword;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class HashedPasswordTest extends TestCase
{
    /** @var array<string, mixed> */
    private static array $options = ['cost' => 4]; // minimum cost for bcrypt

    #[Test]
    public function acceptsAStrongPassword(): void
    {
        $password       = 'test-132-strong-password-with-áçcènt';
        $hashedPassword = HashedPassword::hash($password, self::$options);

        self::assertTrue(password_verify($password, $hashedPassword->getValue()));
    }

    public function acceptsUpTo256Characters(): void
    {
        $randomPassword  = $this->randomString(257);
        $password        = $randomPassword;
        $shorterPassword = substr($randomPassword, 0, -1);

        $hashedPassword = HashedPassword::hash($password, self::$options);

        self::assertTrue($hashedPassword->verify($password));
        self::assertTrue($hashedPassword->verify($password.'a'));
        self::assertFalse($hashedPassword->verify($shorterPassword));
    }

    #[Test]
    public function preventsDdosAttackByReducingPasswordLength(): void
    {
        $randomPassword  = $this->randomString(256);
        $password        = $randomPassword.$this->randomString(30);
        $similarPassword = $randomPassword;
        $hashedPassword  = HashedPassword::hash($password, self::$options);

        self::assertTrue($hashedPassword->verify($similarPassword));
    }

    #[Test]
    public function itMakesLongPasswordSignificantForBcrypt(): void
    {
        $randomPassword = $this->randomString();

        $password   = $randomPassword;
        $nativeHash = password_hash($password, \PASSWORD_BCRYPT, self::$options);

        self::assertTrue(HashedPassword::fromHash($nativeHash)->verify($password));

        $randomPassword = $this->randomString(73);

        $password   = $randomPassword;
        $nativeHash = password_hash($password, \PASSWORD_BCRYPT, self::$options);

        self::assertFalse(HashedPassword::fromHash($nativeHash)->verify($password));
    }

    #[Test]
    public function allowsNulInString(): void
    {
        $randomPassword    = $this->randomString(10);
        $randomPassword[5] = "\0";

        $password       = $randomPassword;
        $hashedPassword = HashedPassword::hash($password, self::$options);

        self::assertTrue($hashedPassword->verify($password));
    }

    #[Test]
    public function cutsMultiBytesCharacters(): void
    {
        $randomPassword = $this->randomString(255);

        // produces 257 characters because à is 2 characters
        $password = $randomPassword.'à';
        // only retain 255 characters instead of 256
        $similarPassword = $randomPassword;
        $hashedPassword  = HashedPassword::hash($password, self::$options);

        self::assertTrue($hashedPassword->verify($similarPassword));
    }

    private function randomString(int $length = 72): string
    {
        $set       = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
        $setLength = \strlen($set);
        $repeat    = 1;
        while ($length > $setLength * $repeat) {
            ++$repeat;
        }

        return str_repeat($set, $repeat)
                |> str_shuffle(...)
                |> (static fn ($x) => substr($x, 0, $length));
    }
}
