<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Application\Exception;

use App\SharedKernel\Application\Exception\InvalidPaginatedResult;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

class InvalidPaginatedResultTest extends TestCase
{
    #[Test]
    public function testPageMustBeAtLeastOneEmbedsValues(): void
    {
        $exception = InvalidPaginatedResult::pageMustBeAtLeastOne(0);

        self::assertStringContainsString('1', $exception->getMessage());
        self::assertStringContainsString('0', $exception->getMessage());
    }

    #[Test]
    public function testPageMustBeAtLeastOneEmbedsBadValue(): void
    {
        $exception = InvalidPaginatedResult::pageMustBeAtLeastOne(-5);

        self::assertStringContainsString('-5', $exception->getMessage());
    }

    #[Test]
    public function testPerPageMustBeAtLeastOneEmbedsValues(): void
    {
        $exception = InvalidPaginatedResult::perPageMustBeAtLeastOne(0);

        self::assertStringContainsString('1', $exception->getMessage());
        self::assertStringContainsString('0', $exception->getMessage());
    }

    #[Test]
    public function testPerPageMustBeAtLeastOneEmbedsBadValue(): void
    {
        $exception = InvalidPaginatedResult::perPageMustBeAtLeastOne(-3);

        self::assertStringContainsString('-3', $exception->getMessage());
    }

    #[Test]
    public function testTotalMustBeNonNegativeEmbedsValues(): void
    {
        $exception = InvalidPaginatedResult::totalMustBeNonNegative(-1);

        self::assertStringContainsString('0', $exception->getMessage());
        self::assertStringContainsString('-1', $exception->getMessage());
    }

    #[Test]
    public function testItemCountExceedsPerPageEmbedsValues(): void
    {
        $exception = InvalidPaginatedResult::itemCountExceedsPerPage(15, 10);

        self::assertStringContainsString('15', $exception->getMessage());
        self::assertStringContainsString('10', $exception->getMessage());
    }

    #[Test]
    public function testIncompletePageEmbedsValues(): void
    {
        $exception = InvalidPaginatedResult::incompletePage(3, 10);

        self::assertStringContainsString('3', $exception->getMessage());
        self::assertStringContainsString('10', $exception->getMessage());
    }
}
