<?php

declare(strict_types=1);

namespace App\User\Infrastructure\Security;

use App\User\Domain\ValueObject\HashedPassword;
use Symfony\Component\PasswordHasher\PasswordHasherInterface;

final readonly class UserPasswordHasher implements PasswordHasherInterface
{
    public function hash(#[\SensitiveParameter] string $plainPassword): string
    {
        return HashedPassword::hash($plainPassword)->getValue();
    }

    public function verify(string $hashedPassword, #[\SensitiveParameter] string $plainPassword, ?string $salt = null): bool
    {
        return HashedPassword::fromHash($hashedPassword)->verify($plainPassword);
    }

    public function needsRehash(string $hashedPassword): bool
    {
        return password_needs_rehash($hashedPassword, \PASSWORD_BCRYPT);
    }
}
