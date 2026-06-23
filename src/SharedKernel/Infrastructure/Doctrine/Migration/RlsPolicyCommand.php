<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration;

enum RlsPolicyCommand
{
    case ALL;
    case SELECT;
    case INSERT;
    case UPDATE;
    case DELETE;
}
