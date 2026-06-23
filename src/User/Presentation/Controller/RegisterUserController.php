<?php

declare(strict_types=1);

namespace App\User\Presentation\Controller;

use App\SharedKernel\Application\Bus\CommandBusInterface;
use App\User\Application\Command\RegisterUser\RegisterUserCommand;
use App\User\Presentation\Request\RegisterUserRequest;
use Nelmio\ApiDocBundle\Attribute\Model;
use OpenApi\Attributes as OpenApi;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Uid\Uuid;

#[OpenApi\Tag(name: 'Auth')]
#[Route('/v1')]
final class RegisterUserController extends AbstractController
{
    public function __construct(private readonly CommandBusInterface $commandBus)
    {
    }

    #[Route('/auth/register', name: 'api.auth.register', methods: ['POST'])]
    #[OpenApi\Post(
        summary: 'Register a new user',
        description: 'Create a new user account with the supplied email and password.',
        requestBody: new OpenApi\RequestBody(
            required: true,
            content: new OpenApi\JsonContent(ref: new Model(type: RegisterUserRequest::class)),
        ),
        responses: [
            new OpenApi\Response(
                response: 201,
                description: 'User registered',
                content: new OpenApi\JsonContent(
                    properties: [
                        new OpenApi\Property(property: 'id', type: 'string', format: 'uuid'),
                        new OpenApi\Property(property: 'email', type: 'string', format: 'email'),
                        new OpenApi\Property(property: 'createdAt', type: 'string', format: 'date-time'),
                    ],
                    type: 'object',
                ),
            ),
            new OpenApi\Response(response: 409, description: 'Email already registered'),
            new OpenApi\Response(response: 422, description: 'Validation error'),
        ]
    )]
    public function __invoke(#[MapRequestPayload] RegisterUserRequest $request): JsonResponse
    {
        $userId    = Uuid::v7()->toRfc4122();
        $createdAt = new \DateTimeImmutable();

        $this->commandBus->dispatch(new RegisterUserCommand(
            userId: $userId,
            email: $request->email,
            password: $request->password,
        ));

        return $this->json([
            'id'        => $userId,
            'email'     => strtolower(trim($request->email)),
            'createdAt' => $createdAt->format(\DateTimeInterface::ATOM),
        ], 201);
    }
}
