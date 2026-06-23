<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration\Exception;

final class SchemaQualifiedIdentifier extends \LogicException
{
    public static function forSql(string $sql, string $schema): self
    {
        return new self(\sprintf(
            'Migration SQL must not contain schema-qualified identifiers (found schema "%s"). Rely on search_path to resolve unqualified names. SQL: "%s".',
            $schema,
            $sql,
        ));
    }

    public static function forTable(string $table): self
    {
        return new self(\sprintf(
            'Table name "%s" must not be schema-qualified. Pass the unqualified table name and let search_path resolve the schema.',
            $table,
        ));
    }
}
