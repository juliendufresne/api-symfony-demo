<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Infrastructure\Security;

use App\User\Domain\ValueObject\HashedPassword;
use App\User\Infrastructure\Security\UserPasswordHasher;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class UserPasswordHasherTest extends TestCase
{
    private const PLAIN = 'correct-horse-battery-staple';

    private UserPasswordHasher $hasher;
    private string $lowCostHash;

    protected function setUp(): void
    {
        $this->hasher      = new UserPasswordHasher();
        $this->lowCostHash = HashedPassword::hash(self::PLAIN, ['cost' => 4])->getValue();
    }

    #[Test]
    public function hashProducesBcryptHashVerifiableByHashedPassword(): void
    {
        $result = $this->hasher->hash(self::PLAIN);

        self::assertStringStartsWith('$2y$', $result);
        self::assertTrue(HashedPassword::fromHash($result)->verify(self::PLAIN));
    }

    #[Test]
    public function verifyReturnsTrueForCorrectPassword(): void
    {
        self::assertTrue($this->hasher->verify($this->lowCostHash, self::PLAIN));
    }

    #[Test]
    public function verifyReturnsFalseForWrongPassword(): void
    {
        self::assertFalse($this->hasher->verify($this->lowCostHash, 'wrong-password'));
    }

    #[Test]
    public function verifyIgnoresSaltParameter(): void
    {
        self::assertTrue($this->hasher->verify($this->lowCostHash, self::PLAIN, 'any-salt'));
    }

    #[Test]
    public function needsRehashReturnsTrueForLowCostHash(): void
    {
        self::assertTrue($this->hasher->needsRehash($this->lowCostHash));
    }

    #[Test]
    public function needsRehashReturnsFalseForCurrentDefaultCostHash(): void
    {
        $currentHash = password_hash('any', \PASSWORD_BCRYPT);

        self::assertFalse($this->hasher->needsRehash($currentHash));
    }
}
