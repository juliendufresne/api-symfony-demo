<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Presentation\Controller;

use App\SharedKernel\Infrastructure\Bus\QueryBus;
use App\User\Application\Query\GetUser\GetUserQuery;
use App\User\Application\Query\UserResponse;
use App\User\Presentation\Controller\GetUserController;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Psr\Container\ContainerInterface;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Component\Messenger\Envelope;
use Symfony\Component\Messenger\MessageBusInterface;
use Symfony\Component\Messenger\Stamp\HandledStamp;

final class GetUserControllerTest extends TestCase
{
    private function makeController(mixed $queryResult): GetUserController
    {
        $envelope = new Envelope(new GetUserQuery('id'))->with(
            new HandledStamp($queryResult, 'handler')
        );

        $bus = $this->createMock(MessageBusInterface::class);
        $bus->expects($this->once())
            ->method('dispatch')
            ->with(self::isInstanceOf(GetUserQuery::class))
            ->willReturn($envelope);

        $container = self::createStub(ContainerInterface::class);
        $container->method('has')->willReturn(false);

        $controller = new GetUserController(new QueryBus($bus));
        $controller->setContainer($container);

        return $controller;
    }

    #[Test]
    public function itReturnsJsonResponseWithUserDataWhenUserIsFound(): void
    {
        $userResponse = new UserResponse(
            id: '00000000-0000-7000-8000-000000000001',
            email: 'alice@example.com',
            createdAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );

        $response = ($this->makeController($userResponse))('00000000-0000-7000-8000-000000000001');

        self::assertSame(200, $response->getStatusCode());

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $response->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame('00000000-0000-7000-8000-000000000001', $data['id']);
        self::assertSame('alice@example.com', $data['email']);
    }

    #[Test]
    public function itThrowsNotFoundHttpExceptionWhenUserIsNotFound(): void
    {
        $this->expectException(NotFoundHttpException::class);
        $this->expectExceptionMessageMatches('/00000000-0000-7000-8000-000000000099/');

        ($this->makeController(null))('00000000-0000-7000-8000-000000000099');
    }
}
