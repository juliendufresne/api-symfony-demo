<?php

declare(strict_types=1);

namespace App\User\Domain\Exception;

use App\SharedKernel\Domain\Exception\DomainException;

final class InvalidEmailException extends DomainException
{
    public static function forValue(string $value): self
    {
        return new self(\sprintf("Invalid email address: '%s'.", $value));
    }
}
