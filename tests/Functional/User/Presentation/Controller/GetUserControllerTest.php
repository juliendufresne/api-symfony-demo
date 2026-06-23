<?php

declare(strict_types=1);

namespace App\Tests\Functional\User\Presentation\Controller;

use App\Tests\Functional\User\AuthenticatedWebTestCase;
use App\User\Infrastructure\Doctrine\Fixture\UserFixture;

final class GetUserControllerTest extends AuthenticatedWebTestCase
{
    public function testItReturns200WithUserDataForExistingUser(): void
    {
        $this->loginAsAlice();
        self::$client->request('GET', '/v1/users/'.UserFixture::UUID_ALICE);

        self::assertResponseIsSuccessful();
        self::assertResponseStatusCodeSame(200);
        self::assertResponseHeaderSame('Content-Type', 'application/json');

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame(UserFixture::UUID_ALICE, $data['id']);
        self::assertSame('alice@example.com', $data['email']);
        self::assertNotEmpty($data['createdAt']);
    }

    public function testItReturns200WithUserDataForAnotherUser(): void
    {
        $this->loginAsAlice();
        self::$client->request('GET', '/v1/users/'.UserFixture::UUID_BOB);

        self::assertResponseIsSuccessful();
        self::assertResponseStatusCodeSame(200);
        self::assertResponseHeaderSame('Content-Type', 'application/json');

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame(UserFixture::UUID_BOB, $data['id']);
        self::assertSame('bob@example.com', $data['email']);
        self::assertNotEmpty($data['createdAt']);
    }

    public function testItReturns404WhenUserDoesNotExist(): void
    {
        $this->loginAsAlice();
        self::$client->request('GET', '/v1/users/00000000-0000-7000-8000-000000000099');

        self::assertResponseStatusCodeSame(404);
    }

    public function testItReturns401WhenNotAuthenticated(): void
    {
        self::$client->request('GET', '/v1/users/'.UserFixture::UUID_ALICE);

        self::assertResponseStatusCodeSame(401);
    }

    public function testItReturns401WhenNotAuthenticatedEvenIfUserDoesNotExist(): void
    {
        self::$client->request('GET', '/v1/users/00000000-0000-7000-8000-000000000099');

        self::assertResponseStatusCodeSame(401);
    }
}
