<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Presentation\Controller;

use App\User\Presentation\Controller\LoginController;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class LoginControllerTest extends TestCase
{
    #[Test]
    public function itReturns200(): void
    {
        $response = (new LoginController())();

        self::assertSame(200, $response->getStatusCode());
    }
}
