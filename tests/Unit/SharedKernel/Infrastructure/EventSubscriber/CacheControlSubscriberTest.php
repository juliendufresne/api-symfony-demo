<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\EventSubscriber;

use App\SharedKernel\Infrastructure\EventSubscriber\CacheControlSubscriber;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Event\ResponseEvent;
use Symfony\Component\HttpKernel\HttpKernelInterface;
use Symfony\Component\HttpKernel\KernelEvents;

final class CacheControlSubscriberTest extends TestCase
{
    private HttpKernelInterface $kernel;
    private CacheControlSubscriber $subscriber;

    protected function setUp(): void
    {
        $this->kernel     = self::createStub(HttpKernelInterface::class);
        $this->subscriber = new CacheControlSubscriber();
    }

    #[Test]
    public function itListensOnKernelResponseAtLowPriority(): void
    {
        $events = CacheControlSubscriber::getSubscribedEvents();

        self::assertArrayHasKey(KernelEvents::RESPONSE, $events);
        self::assertSame(['onKernelResponse', -10], $events[KernelEvents::RESPONSE]);
    }

    #[Test]
    public function noStoreDirectiveIsSetOnMainRequest(): void
    {
        $response = new Response();
        $event    = $this->makeResponseEvent($response);

        $this->subscriber->onKernelResponse($event);

        self::assertTrue($response->headers->hasCacheControlDirective('no-store'));
        self::assertTrue($response->headers->hasCacheControlDirective('private'));
    }

    #[Test]
    public function noStoreOverridesPreviousPublicDirective(): void
    {
        $response = new Response();
        $response->setPublic();
        $response->setMaxAge(3600);

        $event = $this->makeResponseEvent($response);
        $this->subscriber->onKernelResponse($event);

        self::assertTrue($response->headers->hasCacheControlDirective('no-store'));
        self::assertTrue($response->headers->hasCacheControlDirective('private'));
    }

    #[Test]
    public function subrequestResponseIsNotModified(): void
    {
        $request  = Request::create('/sub');
        $response = new Response();

        $event = new ResponseEvent(
            $this->kernel,
            $request,
            HttpKernelInterface::SUB_REQUEST,
            $response,
        );

        $this->subscriber->onKernelResponse($event);

        self::assertFalse($response->headers->hasCacheControlDirective('no-store'));
    }

    private function makeResponseEvent(Response $response): ResponseEvent
    {
        return new ResponseEvent(
            $this->kernel,
            Request::create('/test'),
            HttpKernelInterface::MAIN_REQUEST,
            $response,
        );
    }
}
