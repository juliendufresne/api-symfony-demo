<?php

declare(strict_types=1);

namespace App\User\Application\EventProjection;

final readonly class UpdateUserProjectionMessage
{
    public function __construct(public string $aggregateId)
    {
    }
}
