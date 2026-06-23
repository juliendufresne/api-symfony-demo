<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\EventSubscriber;

use App\SharedKernel\Infrastructure\EventSubscriber\RequestIdSubscriber;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Event\RequestEvent;
use Symfony\Component\HttpKernel\Event\ResponseEvent;
use Symfony\Component\HttpKernel\HttpKernelInterface;
use Symfony\Component\HttpKernel\KernelEvents;

final class RequestIdSubscriberTest extends TestCase
{
    private HttpKernelInterface $kernel;
    private RequestIdSubscriber $subscriber;

    protected function setUp(): void
    {
        $this->kernel     = self::createStub(HttpKernelInterface::class);
        $this->subscriber = new RequestIdSubscriber();
    }

    #[Test]
    public function itListensOnKernelRequestAtHighPriorityAndKernelResponse(): void
    {
        $events = RequestIdSubscriber::getSubscribedEvents();

        self::assertArrayHasKey(KernelEvents::REQUEST, $events);
        self::assertArrayHasKey(KernelEvents::RESPONSE, $events);
        self::assertSame(['onKernelRequest', 512], $events[KernelEvents::REQUEST]);
        self::assertSame(['onKernelResponse', 0], $events[KernelEvents::RESPONSE]);
    }

    #[Test]
    public function requestIdFromXRequestIdHeaderIsPersisted(): void
    {
        $request = Request::create('/test', server: ['HTTP_X_REQUEST_ID' => 'client-id-123']);
        $event   = $this->makeRequestEvent($request);

        $this->subscriber->onKernelRequest($event);

        self::assertSame('client-id-123', $request->attributes->getString('_request_id'));
    }

    #[Test]
    public function requestIdFallsBackToAwsTraceId(): void
    {
        $request = Request::create('/test', server: ['HTTP_X_AMZN_TRACE_ID' => 'Root=1-abc']);
        $event   = $this->makeRequestEvent($request);

        $this->subscriber->onKernelRequest($event);

        self::assertSame('Root=1-abc', $request->attributes->getString('_request_id'));
    }

    #[Test]
    public function requestIdIsGeneratedWhenNoHeaderIsPresent(): void
    {
        $request = Request::create('/test');
        $event   = $this->makeRequestEvent($request);

        $this->subscriber->onKernelRequest($event);

        $id = $request->attributes->getString('_request_id');
        self::assertNotEmpty($id);
        self::assertMatchesRegularExpression('/^[0-9a-f]{32}$/', $id);
    }

    #[Test]
    public function xRequestIdTakesPriorityOverAwsTraceId(): void
    {
        $request = Request::create('/test', server: [
            'HTTP_X_REQUEST_ID'    => 'client-id-wins',
            'HTTP_X_AMZN_TRACE_ID' => 'aws-trace-id',
        ]);
        $event = $this->makeRequestEvent($request);

        $this->subscriber->onKernelRequest($event);

        self::assertSame('client-id-wins', $request->attributes->getString('_request_id'));
    }

    #[Test]
    public function differentRequestsGetDifferentGeneratedIds(): void
    {
        $request1 = Request::create('/a');
        $request2 = Request::create('/b');

        $this->subscriber->onKernelRequest($this->makeRequestEvent($request1));
        $this->subscriber->onKernelRequest($this->makeRequestEvent($request2));

        self::assertNotSame(
            $request1->attributes->getString('_request_id'),
            $request2->attributes->getString('_request_id'),
        );
    }

    #[Test]
    public function subrequestIsIgnoredOnRequest(): void
    {
        $request = Request::create('/sub');
        $event   = new RequestEvent(
            $this->kernel,
            $request,
            HttpKernelInterface::SUB_REQUEST,
        );

        $this->subscriber->onKernelRequest($event);

        self::assertFalse($request->attributes->has('_request_id'));
    }

    #[Test]
    public function requestIdIsAddedToResponseHeader(): void
    {
        $request  = Request::create('/test');
        $response = new Response();
        $request->attributes->set('_request_id', 'resp-id-abc');

        $event = new ResponseEvent(
            $this->kernel,
            $request,
            HttpKernelInterface::MAIN_REQUEST,
            $response,
        );

        $this->subscriber->onKernelResponse($event);

        self::assertSame('resp-id-abc', $response->headers->get('X-Request-ID'));
    }

    #[Test]
    public function subrequestResponseIsIgnored(): void
    {
        $request  = Request::create('/sub');
        $response = new Response();
        $request->attributes->set('_request_id', 'should-not-appear');

        $event = new ResponseEvent(
            $this->kernel,
            $request,
            HttpKernelInterface::SUB_REQUEST,
            $response,
        );

        $this->subscriber->onKernelResponse($event);

        self::assertNull($response->headers->get('X-Request-ID'));
    }

    #[Test]
    public function missingRequestIdAttributeDoesNotAddHeader(): void
    {
        $request  = Request::create('/test');
        $response = new Response();

        $event = new ResponseEvent(
            $this->kernel,
            $request,
            HttpKernelInterface::MAIN_REQUEST,
            $response,
        );

        $this->subscriber->onKernelResponse($event);

        self::assertNull($response->headers->get('X-Request-ID'));
    }

    private function makeRequestEvent(Request $request): RequestEvent
    {
        return new RequestEvent(
            $this->kernel,
            $request,
            HttpKernelInterface::MAIN_REQUEST,
        );
    }
}
