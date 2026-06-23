<?php

declare(strict_types=1);

namespace App\User\Presentation\Controller;

use App\SharedKernel\Application\Bus\QueryBusInterface;
use App\User\Application\Query\GetUser\GetUserQuery;
use OpenApi\Attributes as OpenApi;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\Routing\Attribute\Route;

#[OpenApi\Tag(name: 'Users')]
#[Route('/v1')]
final class GetUserController extends AbstractController
{
    public function __construct(
        private readonly QueryBusInterface $queryBus,
    ) {
    }

    #[Route('/users/{id}', name: 'api.users.get', methods: ['GET'])]
    #[OpenApi\Get(
        summary: 'Get a user by ID',
        description: 'Returns a single user by their UUID identifier.',
        security: [['Bearer' => []]],
        parameters: [
            new OpenApi\Parameter(
                name: 'id',
                in: 'path',
                required: true,
                schema: new OpenApi\Schema(type: 'string', format: 'uuid'),
            ),
        ],
        responses: [
            new OpenApi\Response(
                response: 200,
                description: 'User found',
                content: new OpenApi\JsonContent(
                    properties: [
                        new OpenApi\Property(property: 'id', type: 'string', format: 'uuid', example: '00000000-0000-7000-8000-000000000001'),
                        new OpenApi\Property(property: 'email', type: 'string', format: 'email', example: 'alice@example.com'),
                        new OpenApi\Property(property: 'createdAt', type: 'string', format: 'date-time', example: '1970-01-01T00:00:00+00:00'),
                    ],
                    type: 'object',
                ),
            ),
            new OpenApi\Response(response: 404, description: 'User not found'),
        ]
    )]
    public function __invoke(string $id): JsonResponse
    {
        $user = $this->queryBus->ask(new GetUserQuery($id));

        if (null === $user) {
            throw $this->createNotFoundException(\sprintf("User '%s' not found.", $id));
        }

        return $this->json($user);
    }
}
