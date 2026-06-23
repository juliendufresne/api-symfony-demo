<?php

declare(strict_types=1);

namespace App\User\Presentation\Controller;

use OpenApi\Attributes as OpenApi;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\Routing\Attribute\Route;

#[OpenApi\Tag(name: 'Auth')]
#[Route('/v1')]
final class LoginController extends AbstractController
{
    #[Route('/auth/login', name: 'api.auth.login', methods: ['POST'])]
    #[OpenApi\Post(
        summary: 'Authenticate and receive a JWT',
        description: 'Authenticate with email and password to receive a JWT bearer token.',
        requestBody: new OpenApi\RequestBody(
            required: true,
            content: new OpenApi\JsonContent(
                required: ['email', 'password'],
                properties: [
                    new OpenApi\Property(property: 'email', type: 'string', format: 'email', example: 'alice@example.com'),
                    new OpenApi\Property(property: 'password', type: 'string', example: 'alice_password'),
                ],
                type: 'object',
            ),
        ),
        responses: [
            new OpenApi\Response(
                response: 200,
                description: 'Authentication successful',
                content: new OpenApi\JsonContent(
                    properties: [
                        new OpenApi\Property(property: 'token', type: 'string'),
                    ],
                    type: 'object',
                ),
            ),
            new OpenApi\Response(response: 401, description: 'Invalid credentials'),
        ]
    )]
    public function __invoke(): JsonResponse
    {
        // Symfony Security intercepts POST /v1/auth/login before this runs.
        return new JsonResponse();
    }
}
