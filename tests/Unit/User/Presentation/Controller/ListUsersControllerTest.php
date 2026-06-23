<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Presentation\Controller;

use App\SharedKernel\Application\PaginatedResult;
use App\SharedKernel\Infrastructure\Bus\QueryBus;
use App\User\Application\Query\ListUsers\ListUsersQuery;
use App\User\Application\Query\UserResponse;
use App\User\Presentation\Controller\ListUsersController;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Psr\Container\ContainerInterface;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\Messenger\Envelope;
use Symfony\Component\Messenger\MessageBusInterface;
use Symfony\Component\Messenger\Stamp\HandledStamp;

final class ListUsersControllerTest extends TestCase
{
    private ListUsersQuery $dispatchedQuery;

    private function makeController(PaginatedResult $result): ListUsersController
    {
        $envelope = new Envelope(new ListUsersQuery())->with(
            new HandledStamp($result, 'handler')
        );

        $bus = $this->createMock(MessageBusInterface::class);
        $bus->expects($this->once())
            ->method('dispatch')
            ->willReturnCallback(function (mixed $query) use ($envelope): Envelope {
                \assert($query instanceof ListUsersQuery);
                $this->dispatchedQuery = $query;

                return $envelope;
            });

        $container = self::createStub(ContainerInterface::class);
        $container->method('has')->willReturn(false);

        $controller = new ListUsersController(new QueryBus($bus));
        $controller->setContainer($container);

        return $controller;
    }

    private function makePaginatedResult(): PaginatedResult
    {
        $item = new UserResponse(
            id: '00000000-0000-7000-8000-000000000001',
            email: 'alice@example.com',
            createdAt: new \DateTimeImmutable('1970-01-01T00:00:00+00:00'),
        );

        return new PaginatedResult(items: [$item], total: 1, page: 1, perPage: 20);
    }

    #[Test]
    public function itReturnsJsonResponseWithPaginatedUsers(): void
    {
        $result   = $this->makePaginatedResult();
        $response = ($this->makeController($result))(Request::create('/v1/users'));

        self::assertSame(200, $response->getStatusCode());

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $response->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame(1, $data['total']);
        self::assertSame(1, $data['page']);
        self::assertSame(20, $data['perPage']);
        self::assertFalse($data['hasMore']);

        /** @var list<mixed> $items */
        $items = $data['items'];
        self::assertCount(1, $items);
    }

    #[Test]
    public function itClampsPageToMinimumOne(): void
    {
        ($this->makeController($this->makePaginatedResult()))(
            Request::create('/v1/users', 'GET', ['page' => '0', 'perPage' => '10'])
        );

        self::assertSame(1, $this->dispatchedQuery->page);
        self::assertSame(10, $this->dispatchedQuery->perPage);
    }

    #[Test]
    public function itDefaultToFirstPage(): void
    {
        ($this->makeController($this->makePaginatedResult()))(
            Request::create('/v1/users', 'GET', ['perPage' => '10'])
        );

        self::assertSame(1, $this->dispatchedQuery->page);
    }

    #[Test]
    public function itClampsPerPageToMaximumOneHundred(): void
    {
        ($this->makeController($this->makePaginatedResult()))(
            Request::create('/v1/users', 'GET', ['page' => '1', 'perPage' => '999'])
        );

        self::assertSame(100, $this->dispatchedQuery->perPage);
    }

    #[Test]
    public function itClampsPerPageToMinimumOne(): void
    {
        ($this->makeController($this->makePaginatedResult()))(
            Request::create('/v1/users', 'GET', ['page' => '1', 'perPage' => '0'])
        );

        self::assertSame(1, $this->dispatchedQuery->perPage);
    }

    #[Test]
    public function itDefaultPerPageToTwenty(): void
    {
        ($this->makeController($this->makePaginatedResult()))(
            Request::create('/v1/users', 'GET', ['page' => '1'])
        );

        self::assertSame(20, $this->dispatchedQuery->perPage);
    }
}
