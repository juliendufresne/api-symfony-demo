<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Exception;

final class UnknownEventTypeException extends \RuntimeException
{
    public static function forType(string $type): self
    {
        return new self("Unknown event type: {$type}");
    }
}
