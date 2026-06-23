<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Domain\Exception;

use App\SharedKernel\Domain\Exception\ConflictException;
use App\SharedKernel\Domain\Exception\DomainException;
use App\SharedKernel\Domain\Exception\NotFoundException;
use App\SharedKernel\Domain\Exception\UnauthorizedException;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class DomainExceptionTest extends TestCase
{
    #[Test]
    public function notFoundExceptionCanBeCaughtAsDomainException(): void
    {
        $this->expectException(DomainException::class);
        $this->expectExceptionMessage('not found');

        throw new NotFoundException('not found');
    }

    #[Test]
    public function conflictExceptionCanBeCaughtAsDomainException(): void
    {
        $this->expectException(DomainException::class);
        $this->expectExceptionMessage('conflict');

        throw new ConflictException('conflict');
    }

    #[Test]
    public function unauthorizedExceptionCanBeCaughtAsDomainException(): void
    {
        $this->expectException(DomainException::class);
        $this->expectExceptionMessage('unauthorized');

        throw new UnauthorizedException('unauthorized');
    }
}
