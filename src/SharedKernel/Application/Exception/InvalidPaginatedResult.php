<?php

declare(strict_types=1);

namespace App\SharedKernel\Application\Exception;

final class InvalidPaginatedResult extends \InvalidArgumentException
{
    public static function pageMustBeAtLeastOne(int $page): self
    {
        return new self(\sprintf('Page must be greater than or equal to 1, got %d.', $page));
    }

    public static function perPageMustBeAtLeastOne(int $perPage): self
    {
        return new self(\sprintf('Items per page must be greater than or equal to 1, got %d.', $perPage));
    }

    public static function totalMustBeNonNegative(int $total): self
    {
        return new self(\sprintf('Total must be greater than or equal to 0, got %d.', $total));
    }

    public static function itemCountExceedsPerPage(int $count, int $perPage): self
    {
        return new self(\sprintf('Item count (%d) cannot exceed items per page (%d).', $count, $perPage));
    }

    public static function incompletePage(int $count, int $perPage): self
    {
        return new self(\sprintf('Item count (%d) is less than items per page (%d) but is not on the last page.', $count, $perPage));
    }
}
