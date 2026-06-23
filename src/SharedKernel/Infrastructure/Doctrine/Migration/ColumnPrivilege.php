<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration;

enum ColumnPrivilege
{
    case SELECT;
    case INSERT;
    case UPDATE;
}
