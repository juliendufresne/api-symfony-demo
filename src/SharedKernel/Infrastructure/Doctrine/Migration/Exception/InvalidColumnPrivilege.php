<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration\Exception;

use App\SharedKernel\Infrastructure\Doctrine\Migration\ColumnPrivilege;

final class InvalidColumnPrivilege extends \RuntimeException
{
    public static function forPrivilege(
        string $table,
        string $column,
        mixed $privilege,
    ): self {
        $privilegeName = \sprintf('of type "%s"', get_debug_type($privilege));
        if (\is_scalar($privilege)) {
            $privilegeName = '"'.$privilege.'"';
        }

        return new self(\sprintf(
            'Invalid column-level privilege %s on column "%s" of table "%s". Use one of %s cases.',
            $privilegeName,
            $column,
            $table,
            ColumnPrivilege::class
        ));
    }
}
