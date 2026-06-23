<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration\Exception;

final class ForbiddenSearchPathModification extends \LogicException
{
    public static function forSql(string $sql): self
    {
        return new self(\sprintf(
            'Migration SQL must not modify search_path. Use SearchPathMiddleware instead. SQL: "%s".',
            $sql,
        ));
    }
}
