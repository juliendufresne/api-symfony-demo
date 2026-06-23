<?php

declare(strict_types=1);

namespace App\Tests\Functional\User\Presentation\Controller;

use App\Tests\Functional\User\AuthenticatedWebTestCase;

final class LoginControllerTest extends AuthenticatedWebTestCase
{
    public function testValidCredentialsReturns200WithToken(): void
    {
        self::$client->request(
            'POST',
            '/v1/auth/login',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['email' => 'alice@example.com', 'password' => 'alice_password'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(200);
        self::assertResponseHeaderSame('Content-Type', 'application/json');

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertArrayHasKey('token', $data);
        self::assertNotEmpty($data['token']);
    }

    public function testWrongPasswordReturns401(): void
    {
        self::$client->request(
            'POST',
            '/v1/auth/login',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['email' => 'alice@example.com', 'password' => 'wrong'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(401);
    }

    public function testUnknownEmailReturns401(): void
    {
        self::$client->request(
            'POST',
            '/v1/auth/login',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['email' => 'unknown@example.com', 'password' => 'alice_password'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(401);
    }

    public function testMissingPasswordReturns400(): void
    {
        self::$client->request(
            'POST',
            '/v1/auth/login',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['email' => 'alice@example.com'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(400);
    }

    public function testMissingEmailReturns400(): void
    {
        self::$client->request(
            'POST',
            '/v1/auth/login',
            [],
            [],
            ['CONTENT_TYPE' => 'application/json'],
            json_encode(['password' => 'alice_password'], \JSON_THROW_ON_ERROR),
        );

        self::assertResponseStatusCodeSame(400);
    }
}
