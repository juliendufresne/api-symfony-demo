<?php

declare(strict_types=1);

namespace App\SharedKernel\Domain\Exception;

final class InvalidEventPayloadException extends DomainException
{
    public static function missingKey(string $key): self
    {
        return new self(\sprintf("Expected string for key '%s' in event payload.", $key));
    }
}
