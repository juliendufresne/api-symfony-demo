<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration;

enum TablePrivilege
{
    case SELECT;
    case INSERT;
    case UPDATE;
    case DELETE;
    case TRUNCATE;
    case REFERENCES;
    case TRIGGER;
    case ALL;

    /**
     * @return array<TablePrivilege>
     */
    public static function allowedPrivileges(): array
    {
        return array_filter(self::cases(), static fn ($c) => $c->isAllowed());
    }

    public function isAllowed(): bool
    {
        return match ($this) {
            self::SELECT,
            self::INSERT,
            self::UPDATE,
            self::DELETE => true,
            default      => false,
        };
    }
}
