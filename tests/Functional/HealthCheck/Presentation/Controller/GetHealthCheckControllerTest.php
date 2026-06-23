<?php

declare(strict_types=1);

namespace App\Tests\Functional\HealthCheck\Presentation\Controller;

use App\SharedKernel\Infrastructure\EventSubscriber\ProblemDetailsExceptionSubscriber;
use Symfony\Bundle\FrameworkBundle\Test\WebTestCase;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpKernel\Event\ExceptionEvent;
use Symfony\Component\HttpKernel\HttpKernelInterface;

final class GetHealthCheckControllerTest extends WebTestCase
{
    public function testHealthCheckReturns200WithStatusOkAndDatabaseCheck(): void
    {
        $client = static::createClient();
        $client->request('GET', '/health');

        self::assertResponseIsSuccessful();
        self::assertResponseStatusCodeSame(200);
        self::assertResponseHeaderSame('Content-Type', 'application/json');

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame('ok', $data['status']);
        self::assertIsArray($data['checks']);
        self::assertArrayHasKey('database', $data['checks']);
        self::assertTrue((bool) $data['checks']['database']);
    }

    public function testHealthCheckResponseIncludesRequestIdHeader(): void
    {
        $client = static::createClient();
        $client->request('GET', '/health', server: ['HTTP_X_REQUEST_ID' => 'test-id-abc']);

        self::assertResponseIsSuccessful();
        self::assertSame('test-id-abc', $client->getResponse()->headers->get('X-Request-ID'));
    }

    public function testUnknownRouteReturnsProblemDetails404(): void
    {
        $client = static::createClient(['debug' => false]);
        $client->request('GET', '/route-that-does-not-exist-'.uniqid(more_entropy: true));

        self::assertResponseStatusCodeSame(404);
        self::assertResponseHeaderSame('Content-Type', 'application/problem+json');

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $client->getResponse()->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame('about:blank', $data['type']);
        self::assertSame(404, $data['status']);
        self::assertArrayHasKey('title', $data);
        self::assertArrayHasKey('detail', $data);
        self::assertNotEmpty($data['detail'] ?? '');
    }

    public function testUnhandledExceptionReturnsProblemDetails500WithNoInternalsExposed(): void
    {
        static::createClient(['debug' => false]);

        /** @var ProblemDetailsExceptionSubscriber $subscriber */
        $subscriber = static::getContainer()->get(ProblemDetailsExceptionSubscriber::class);

        $kernel = static::$kernel;
        self::assertNotNull($kernel);

        $event = new ExceptionEvent(
            $kernel,
            Request::create('/test'),
            HttpKernelInterface::MAIN_REQUEST,
            new \RuntimeException('Internal error detail that must not be exposed'),
        );

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        self::assertSame(500, $response->getStatusCode());
        self::assertSame('application/problem+json', $response->headers->get('Content-Type'));

        /** @var array<string, mixed> $data */
        $data = json_decode((string) $response->getContent(), true, 512, \JSON_THROW_ON_ERROR);
        self::assertSame('about:blank', $data['type']);
        self::assertSame(500, $data['status']);
        self::assertSame('An unexpected error occurred.', $data['detail']);
        self::assertStringNotContainsString('Internal error detail', (string) $response->getContent());
    }
}
