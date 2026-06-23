<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration\Exception;

use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;

final class InvalidTablePrivilege extends \RuntimeException
{
    public static function forDisallowedPrivilege(
        string $table,
        TablePrivilege $privilege,
    ): self {
        return new self(\sprintf(
            'Table-level privilege "%s" on table "%s" is a valid PostgreSQL privilege but is not permitted for the application user. Allowed values are: %s.',
            $privilege->name,
            $table,
            array_map(static fn (TablePrivilege $privilege) => $privilege->name, TablePrivilege::allowedPrivileges())
                |> (static fn ($names) => implode(', ', $names)),
        ));
    }
}
