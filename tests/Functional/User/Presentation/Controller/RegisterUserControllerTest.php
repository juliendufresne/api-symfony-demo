<?php

declare(strict_types=1);

namespace App\Tests\Functional\User\Presentation\Controller;

use App\Tests\Functional\User\AuthenticatedWebTestCase;

final class RegisterUserControllerTest extends AuthenticatedWebTestCase
{
    public function testValidPayloadReturns201WithUserData(): void
    {
        self::$client->request(
            'POST',
            '/v1/auth/register',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['email' => 'newuser@example.com', 'password' => 'Password1!'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(201);
        self::assertResponseHeaderSame('Content-Type', 'application/json');

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertArrayHasKey('id', $data);
        self::assertSame('newuser@example.com', $data['email']);
        self::assertNotEmpty($data['createdAt']);
    }

    public function testDuplicateEmailReturns409ProblemDetails(): void
    {
        // alice@example.com is already loaded by the fixture
        self::$client->request(
            'POST',
            '/v1/auth/register',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['email' => 'alice@example.com', 'password' => 'Password1!'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(409);
        self::assertResponseHeaderSame('Content-Type', 'application/problem+json');
    }

    public function testMissingPasswordReturns422ProblemDetails(): void
    {
        self::$client->request(
            'POST',
            '/v1/auth/register',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['email' => 'newuser@example.com'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(422);
        self::assertResponseHeaderSame('Content-Type', 'application/problem+json');
    }

    public function testMissingEmailReturns422ProblemDetails(): void
    {
        self::$client->request(
            'POST',
            '/v1/auth/register',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['password' => 'Password1!'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(422);
        self::assertResponseHeaderSame('Content-Type', 'application/problem+json');
    }

    public function testUnauthenticatedGetUsersReturns401(): void
    {
        self::$client->request('GET', '/v1/users');

        self::assertResponseStatusCodeSame(401);
    }
}
