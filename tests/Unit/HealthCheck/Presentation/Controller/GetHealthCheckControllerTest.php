<?php

declare(strict_types=1);

namespace App\Tests\Unit\HealthCheck\Presentation\Controller;

use App\HealthCheck\Application\Query\GetHealthCheck\GetHealthCheckQuery;
use App\HealthCheck\Application\Query\GetHealthCheck\HealthCheckResult;
use App\HealthCheck\Presentation\Controller\GetHealthCheckController;
use App\SharedKernel\Infrastructure\Bus\QueryBus;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Psr\Container\ContainerInterface;
use Symfony\Component\Messenger\Envelope;
use Symfony\Component\Messenger\MessageBusInterface;
use Symfony\Component\Messenger\Stamp\HandledStamp;

final class GetHealthCheckControllerTest extends TestCase
{
    #[Test]
    public function itReturns200WhenStatusIsOk(): void
    {
        $result   = new HealthCheckResult(status: 'ok', checks: ['database' => true]);
        $response = $this->invokeController($result);

        self::assertSame(200, $response->getStatusCode());

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $response->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame('ok', $data['status']);
        self::assertSame(['database' => true], $data['checks']);
    }

    #[Test]
    public function itReturns503WhenStatusIsDegraded(): void
    {
        $result   = new HealthCheckResult(status: 'degraded', checks: ['database' => false]);
        $response = $this->invokeController($result);

        self::assertSame(503, $response->getStatusCode());

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $response->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame('degraded', $data['status']);
        self::assertSame(['database' => false], $data['checks']);
    }

    private function invokeController(HealthCheckResult $result): \Symfony\Component\HttpFoundation\JsonResponse
    {
        $envelope = new Envelope(new GetHealthCheckQuery())->with(new HandledStamp($result, 'GetHealthCheckHandler'));

        $messageBus = $this->createMock(MessageBusInterface::class);
        $messageBus->expects($this->once())
            ->method('dispatch')
            ->with(self::isInstanceOf(GetHealthCheckQuery::class))
            ->willReturn($envelope);

        $container = self::createStub(ContainerInterface::class);
        $container->method('has')->willReturn(false);

        $controller = new GetHealthCheckController(new QueryBus($messageBus));
        $controller->setContainer($container);

        return ($controller)();
    }
}
