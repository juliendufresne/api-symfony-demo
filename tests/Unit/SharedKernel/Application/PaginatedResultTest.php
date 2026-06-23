<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Application;

use App\SharedKernel\Application\Exception\InvalidPaginatedResult;
use App\SharedKernel\Application\PaginatedResult;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

class PaginatedResultTest extends TestCase
{
    // -------------------------------------------------------------------------
    // __construct()
    // -------------------------------------------------------------------------

    #[Test]
    public function testPageZeroThrows(): void
    {
        $this->expectException(InvalidPaginatedResult::class);
        $this->expectExceptionMessage('Page must be greater than or equal to 1, got 0');

        new PaginatedResult(items: [], total: 0, page: 0, perPage: 10);
    }

    #[Test]
    public function testNegativePageThrows(): void
    {
        $this->expectException(InvalidPaginatedResult::class);
        $this->expectExceptionMessage('Page must be greater than or equal to 1, got -1');

        new PaginatedResult(items: [], total: 0, page: -1, perPage: 10);
    }

    #[Test]
    public function testPerPageZeroThrows(): void
    {
        $this->expectException(InvalidPaginatedResult::class);
        $this->expectExceptionMessage('Items per page must be greater than or equal to 1, got 0');

        new PaginatedResult(items: [], total: 0, page: 1, perPage: 0);
    }

    #[Test]
    public function testNegativePerPageThrows(): void
    {
        $this->expectException(InvalidPaginatedResult::class);
        $this->expectExceptionMessage('Items per page must be greater than or equal to 1, got -1');

        new PaginatedResult(items: [], total: 0, page: 1, perPage: -1);
    }

    #[Test]
    public function testNegativeTotalThrows(): void
    {
        $this->expectException(InvalidPaginatedResult::class);
        $this->expectExceptionMessage('Total must be greater than or equal to 0, got -1');

        new PaginatedResult(items: [], total: -1, page: 1, perPage: 10);
    }

    #[Test]
    public function testItemCountExceedingPerPageThrows(): void
    {
        $this->expectException(InvalidPaginatedResult::class);
        $this->expectExceptionMessage('Item count (11) cannot exceed items per page (10).');

        new PaginatedResult(items: array_fill(0, 11, null), total: 11, page: 1, perPage: 10);
    }

    #[Test]
    public function testIncompleteNonLastPageThrows(): void
    {
        $this->expectException(InvalidPaginatedResult::class);
        $this->expectExceptionMessage('Item count (5) is less than items per page (10) but is not on the last page.');

        new PaginatedResult(items: array_fill(0, 5, null), total: 20, page: 1, perPage: 10);
    }

    #[Test]
    public function testIncompleteLastPageIsValid(): void
    {
        $result = new PaginatedResult(items: array_fill(0, 5, null), total: 15, page: 2, perPage: 10);

        self::assertFalse($result->hasMore());
    }

    #[Test]
    public function testEmptyFirstPageWithZeroTotalIsValid(): void
    {
        $result = new PaginatedResult(items: [], total: 0, page: 1, perPage: 10);

        self::assertFalse($result->hasMore());
    }

    #[Test]
    public function testSinglePerPageIsValid(): void
    {
        $result = new PaginatedResult(items: array_fill(0, 1, null), total: 1, page: 1, perPage: 1);

        self::assertFalse($result->hasMore());
    }

    // -------------------------------------------------------------------------
    // hasMore()
    // -------------------------------------------------------------------------

    /**
     * @return array<string, array{int, int, int, list<mixed>, bool}>
     */
    public static function provideHasMore(): array
    {
        return [
            'full first page, no more'         => [1, 10, 10, array_fill(0, 10, null), false],
            'full first page, has more'        => [1, 10, 11, array_fill(0, 10, null), true],
            'full second page, no more'        => [2, 5, 10, array_fill(0, 5, null), false],
            'full second page, has more'       => [2, 5, 11, array_fill(0, 5, null), true],
            'partial last page'                => [2, 10, 15, array_fill(0, 5, null), false],
            'empty last page (exact multiple)' => [2, 5, 5, [], false],
        ];
    }

    /**
     * @param list<mixed> $items
     */
    #[Test]
    #[DataProvider('provideHasMore')]
    public function testHasMore(int $page, int $perPage, int $total, array $items, bool $expectedResult): void
    {
        $result = new PaginatedResult(items: $items, total: $total, page: $page, perPage: $perPage);

        self::assertSame($expectedResult, $result->hasMore());
    }
}
