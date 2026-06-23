<?php

declare(strict_types=1);

namespace App\User\Domain\ValueObject;

final readonly class HashedPassword
{
    private function __construct(private string $hash)
    {
    }

    /**
     * @param array<string,mixed> $options optional options for password_hash function
     */
    public static function hash(#[\SensitiveParameter] string $plainPassword, array $options = []): self
    {
        return new self(password_hash(self::preHash($plainPassword), \PASSWORD_BCRYPT, $options));
    }

    public static function fromHash(string $hash): self
    {
        return new self($hash);
    }

    public function verify(#[\SensitiveParameter] string $plainPassword): bool
    {
        return password_verify(self::preHash($plainPassword), $this->hash);
    }

    public function getValue(): string
    {
        return $this->hash;
    }

    private static function preHash(#[\SensitiveParameter] string $plainPassword): string
    {
        // prevents an attacker from DDOSing the server by sending long strings to hasher
        if (257 <= \strlen($plainPassword)) {
            $plainPassword = mb_strcut($plainPassword, 0, 256);
        }

        // bcrypt only read the first 72 characters of the password
        if (72 < \strlen($plainPassword) || str_contains($plainPassword, "\0")) {
            $plainPassword = base64_encode(hash('sha512', $plainPassword, true));
        }

        return $plainPassword;
    }
}
