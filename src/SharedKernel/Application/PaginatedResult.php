<?php

declare(strict_types=1);

namespace App\SharedKernel\Application;

use App\SharedKernel\Application\Exception\InvalidPaginatedResult;

final readonly class PaginatedResult
{
    /**
     * @param list<mixed> $items
     */
    public function __construct(
        public array $items,
        public int $total,
        public int $page,
        public int $perPage,
    ) {
        if ($page < 1) {
            throw InvalidPaginatedResult::pageMustBeAtLeastOne($page);
        }
        if ($perPage < 1) {
            throw InvalidPaginatedResult::perPageMustBeAtLeastOne($perPage);
        }
        if ($total < 0) {
            throw InvalidPaginatedResult::totalMustBeNonNegative($total);
        }
        $count = \count($items);
        if ($count > $perPage) {
            throw InvalidPaginatedResult::itemCountExceedsPerPage($count, $perPage);
        }
        if ($count < $perPage && $this->hasMore()) {
            throw InvalidPaginatedResult::incompletePage($count, $perPage);
        }
    }

    public function hasMore(): bool
    {
        return ($this->page * $this->perPage) < $this->total;
    }
}
