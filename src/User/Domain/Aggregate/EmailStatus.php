<?php

declare(strict_types=1);

namespace App\User\Domain\Aggregate;

enum EmailStatus
{
    case Available;
    case Reserved;
    case Used;
}
