<?php

declare(strict_types=1);

namespace App\Tests\Functional\User\Presentation\Controller;

use App\Tests\Functional\User\AuthenticatedWebTestCase;

final class ListUsersControllerTest extends AuthenticatedWebTestCase
{
    public function testItReturns200WithPaginatedUsersUsingDefaults(): void
    {
        $this->loginAsAlice();
        self::$client->request('GET', '/v1/users');

        self::assertResponseIsSuccessful();
        self::assertResponseStatusCodeSame(200);
        self::assertResponseHeaderSame('Content-Type', 'application/json');

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame(2, $data['total']);
        self::assertSame(1, $data['page']);
        self::assertSame(20, $data['perPage']);
        self::assertFalse($data['hasMore']);

        /** @var list<mixed> $items */
        $items = $data['items'];
        self::assertCount(2, $items);
    }

    public function testItReturns200WithFirstPageHasMoreTrue(): void
    {
        $this->loginAsAlice();
        self::$client->request('GET', '/v1/users?page=1&perPage=1');

        self::assertResponseStatusCodeSame(200);

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);

        /** @var list<mixed> $items */
        $items = $data['items'];
        self::assertCount(1, $items);
        self::assertSame(2, $data['total']);
        self::assertTrue($data['hasMore']);
    }

    public function testItReturns200WithSecondPage(): void
    {
        $this->loginAsAlice();
        self::$client->request('GET', '/v1/users?page=2&perPage=1');

        self::assertResponseStatusCodeSame(200);

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);

        /** @var list<mixed> $items */
        $items = $data['items'];
        self::assertCount(1, $items);
        self::assertFalse($data['hasMore']);
    }

    public function testItClampsPerPageToMaximumOf100(): void
    {
        $this->loginAsAlice();
        self::$client->request('GET', '/v1/users?perPage=200');

        self::assertResponseStatusCodeSame(200);

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame(100, $data['perPage']);
        self::assertSame(2, $data['total']);

        /** @var list<mixed> $items */
        $items = $data['items'];
        self::assertCount(2, $items);
    }

    public function testItClampsPageToMinimumOf1(): void
    {
        $this->loginAsAlice();
        self::$client->request('GET', '/v1/users?page=0');

        self::assertResponseStatusCodeSame(200);

        /** @var array<string, mixed> $data */
        $data = json_decode((string) self::$client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame(1, $data['page']);
        self::assertSame(2, $data['total']);

        /** @var list<mixed> $items */
        $items = $data['items'];
        self::assertCount(2, $items);
    }

    public function testItReturns401WhenNotAuthenticated(): void
    {
        self::$client->request('GET', '/v1/users');

        self::assertResponseStatusCodeSame(401);
    }
}
