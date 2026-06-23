<?php

declare(strict_types=1);

namespace App\User\Domain\ValueObject;

use App\User\Domain\Exception\InvalidEmailException;

final readonly class Email
{
    private function __construct(private string $value)
    {
    }

    public static function from(string $value): self
    {
        $normalized = strtolower(trim($value));

        if (false === filter_var($normalized, \FILTER_VALIDATE_EMAIL)) {
            throw InvalidEmailException::forValue($value);
        }

        return new self($normalized);
    }

    public function getValue(): string
    {
        return $this->value;
    }

    public function equals(self $other): bool
    {
        return $this->value === $other->value;
    }

    public function __toString(): string
    {
        return $this->value;
    }
}
