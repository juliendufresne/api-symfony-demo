<?php

declare(strict_types=1);

namespace App\User\Presentation\Controller;

use App\SharedKernel\Application\Bus\QueryBusInterface;
use App\SharedKernel\Application\PaginatedResult;
use App\User\Application\Query\ListUsers\ListUsersQuery;
use OpenApi\Attributes as OpenApi;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\Routing\Attribute\Route;

#[OpenApi\Tag(name: 'Users')]
#[Route('/v1')]
final class ListUsersController extends AbstractController
{
    public function __construct(
        private readonly QueryBusInterface $queryBus,
    ) {
    }

    #[Route('/users', name: 'api.users.list', methods: ['GET'])]
    #[OpenApi\Get(
        summary: 'List users',
        description: 'Returns a paginated list of all users.',
        security: [['Bearer' => []]],
        parameters: [
            new OpenApi\Parameter(
                name: 'page',
                in: 'query',
                schema: new OpenApi\Schema(type: 'integer', default: 1, minimum: 1),
            ),
            new OpenApi\Parameter(
                name: 'perPage',
                in: 'query',
                schema: new OpenApi\Schema(type: 'integer', default: 20, minimum: 1, maximum: 100),
            ),
        ],
        responses: [
            new OpenApi\Response(
                response: 200,
                description: 'Paginated list of users',
                content: new OpenApi\JsonContent(
                    properties: [
                        new OpenApi\Property(property: 'items', type: 'array', items: new OpenApi\Items(
                            properties: [
                                new OpenApi\Property(property: 'id', type: 'string', format: 'uuid', example: '00000000-0000-7000-8000-000000000001'),
                                new OpenApi\Property(property: 'email', type: 'string', format: 'email', example: 'alice@example.com'),
                                new OpenApi\Property(property: 'createdAt', type: 'string', format: 'date-time', example: '1970-01-01T00:00:00+00:00'),
                            ],
                            type: 'object',
                        )),
                        new OpenApi\Property(property: 'total', type: 'integer', example: 2),
                        new OpenApi\Property(property: 'page', type: 'integer', example: 1),
                        new OpenApi\Property(property: 'perPage', type: 'integer', example: 20),
                        new OpenApi\Property(property: 'hasMore', type: 'boolean', example: false),
                    ],
                    type: 'object',
                ),
            ),
        ]
    )]
    public function __invoke(Request $request): JsonResponse
    {
        $defaultPage = 1;
        $page        = max($defaultPage, (int) $request->query->get('page', $defaultPage));
        $perPage     = min(100, max(1, (int) $request->query->get('perPage', 20)));

        /** @var PaginatedResult $result */
        $result = $this->queryBus->ask(new ListUsersQuery($page, $perPage));

        return $this->json([
            'items'   => $result->items,
            'total'   => $result->total,
            'page'    => $result->page,
            'perPage' => $result->perPage,
            'hasMore' => $result->hasMore(),
        ]);
    }
}
