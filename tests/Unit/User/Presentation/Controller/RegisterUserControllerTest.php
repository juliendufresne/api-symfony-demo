<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Presentation\Controller;

use App\SharedKernel\Application\Bus\CommandBusInterface;
use App\User\Application\Command\RegisterUser\RegisterUserCommand;
use App\User\Presentation\Controller\RegisterUserController;
use App\User\Presentation\Request\RegisterUserRequest;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Psr\Container\ContainerInterface;

final class RegisterUserControllerTest extends TestCase
{
    private function makeController(CommandBusInterface $commandBus): RegisterUserController
    {
        $container = self::createStub(ContainerInterface::class);
        $container->method('has')->willReturn(false);

        $controller = new RegisterUserController($commandBus);
        $controller->setContainer($container);

        return $controller;
    }

    #[Test]
    public function itDispatchesCommandAndReturns201(): void
    {
        $commandBus = $this->createMock(CommandBusInterface::class);
        $commandBus->expects(self::once())
            ->method('dispatch')
            ->with(self::isInstanceOf(RegisterUserCommand::class));

        $request           = new RegisterUserRequest();
        $request->email    = 'Alice@EXAMPLE.COM';
        $request->password = 'Password1!';

        $response = ($this->makeController($commandBus))($request);

        self::assertSame(201, $response->getStatusCode());

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $response->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame('alice@example.com', $data['email']);
        self::assertArrayHasKey('id', $data);
        self::assertArrayHasKey('createdAt', $data);
    }

    #[Test]
    public function itTrimsWhitespaceFromEmailInResponse(): void
    {
        $commandBus = self::createStub(CommandBusInterface::class);

        $request           = new RegisterUserRequest();
        $request->email    = '  alice@example.com  ';
        $request->password = 'Password1!';

        $response = ($this->makeController($commandBus))($request);

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $response->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame('alice@example.com', $data['email']);
    }
}
