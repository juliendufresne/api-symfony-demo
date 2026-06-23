<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Exception;

final class InvalidStoredEventException extends \RuntimeException
{
    public static function missingType(): self
    {
        return new self('Missing or invalid event type in payload.');
    }
}
