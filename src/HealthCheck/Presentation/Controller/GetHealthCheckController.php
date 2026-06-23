<?php

declare(strict_types=1);

namespace App\HealthCheck\Presentation\Controller;

use App\HealthCheck\Application\Query\GetHealthCheck\GetHealthCheckQuery;
use App\HealthCheck\Application\Query\GetHealthCheck\HealthCheckResult;
use App\SharedKernel\Application\Bus\QueryBusInterface;
use Nelmio\ApiDocBundle\Attribute\Model;
use OpenApi\Attributes as OpenApi;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Attribute\Route;

#[OpenApi\Tag(name: 'Health')]
final class GetHealthCheckController extends AbstractController
{
    public function __construct(
        private readonly QueryBusInterface $queryBus,
    ) {
    }

    #[Route('/health', name: 'app.health', methods: ['GET'])]
    #[OpenApi\Get(
        summary: 'Health check',
        description: 'Returns the application health status. Use this endpoint for load balancer health probes.',
        responses: [
            new OpenApi\Response(
                response: 200,
                description: 'Application is healthy',
                content: new OpenApi\JsonContent(ref: new Model(type: HealthCheckResult::class))
            ),
            new OpenApi\Response(
                response: 503,
                description: 'Application is degraded — one or more dependencies are unreachable',
                content: new OpenApi\JsonContent(ref: new Model(type: HealthCheckResult::class))
            ),
        ]
    )]
    public function __invoke(): JsonResponse
    {
        /** @var HealthCheckResult $result */
        $result     = $this->queryBus->ask(new GetHealthCheckQuery());
        $statusCode = 'ok' === $result->status ? Response::HTTP_OK : Response::HTTP_SERVICE_UNAVAILABLE;

        return $this->json($result, $statusCode);
    }
}
