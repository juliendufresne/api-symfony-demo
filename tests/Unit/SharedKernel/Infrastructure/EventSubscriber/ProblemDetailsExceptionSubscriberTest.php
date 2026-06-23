<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\EventSubscriber;

use App\SharedKernel\Domain\Exception\ConflictException;
use App\SharedKernel\Domain\Exception\NotFoundException;
use App\SharedKernel\Domain\Exception\UnauthorizedException;
use App\SharedKernel\Infrastructure\EventSubscriber\ProblemDetailsExceptionSubscriber;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Psr\Log\LoggerInterface;
use Psr\Log\NullLogger;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Event\ExceptionEvent;
use Symfony\Component\HttpKernel\Exception\HttpException;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Component\HttpKernel\Exception\UnprocessableEntityHttpException;
use Symfony\Component\HttpKernel\HttpKernelInterface;
use Symfony\Component\HttpKernel\KernelEvents;
use Symfony\Component\Validator\ConstraintViolation;
use Symfony\Component\Validator\ConstraintViolationList;
use Symfony\Component\Validator\Exception\ValidationFailedException;

final class ProblemDetailsExceptionSubscriberTest extends TestCase
{
    private HttpKernelInterface $kernel;

    protected function setUp(): void
    {
        $this->kernel = self::createStub(HttpKernelInterface::class);
    }

    #[Test]
    public function itListensOnKernelException(): void
    {
        $events = ProblemDetailsExceptionSubscriber::getSubscribedEvents();

        self::assertArrayHasKey(KernelEvents::EXCEPTION, $events);
        self::assertSame(['onKernelException', 10], $events[KernelEvents::EXCEPTION]);
    }

    // ── HTTP exceptions ──────────────────────────────────────────────────────

    #[Test]
    public function httpExceptionProducesProblemDetailsWithMatchingStatusCode(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent(new NotFoundHttpException('Resource X not found'));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body = $this->decode($response->getContent());

        self::assertSame(404, $response->getStatusCode());
        self::assertSame('application/problem+json', $response->headers->get('Content-Type'));
        self::assertSame('about:blank', $body['type']);
        self::assertSame(404, $body['status']);
        self::assertArrayHasKey('title', $body);
        self::assertArrayHasKey('detail', $body);
        self::assertSame(Response::$statusTexts[404], $body['title']);
        self::assertSame(Response::$statusTexts[404], $body['detail']);
    }

    #[Test]
    public function httpExceptionMessageIsHiddenInProductionMode(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent(new NotFoundHttpException('sensitive internal detail'));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body   = $this->decode($response->getContent());
        $detail = $body['detail'];
        $title  = $body['title'];
        self::assertIsString($detail);
        self::assertIsString($title);
        self::assertStringNotContainsString('sensitive internal detail', $detail);
    }

    #[Test]
    public function customHttpExceptionProduceDefaultErrorTitle(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent(HttpException::fromStatusCode(199, 'sensitive internal detail'));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body   = $this->decode($response->getContent());
        $detail = $body['detail'];
        $title  = $body['title'];
        self::assertIsString($detail);
        self::assertIsString($title);
        self::assertStringNotContainsString('sensitive internal detail', $detail);
        self::assertSame('Error', $title);
        self::assertSame('Error', $detail);
    }

    #[Test]
    public function httpExceptionPropagatesHeaders(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent(new NotFoundHttpException('sensitive internal detail', headers: ['X-Test' => 'Test']));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        self::assertTrue($response->headers->contains('X-Test', 'Test'));
    }

    #[Test]
    public function httpExceptionIsNotHandledInDebugMode(): void
    {
        $subscriber = $this->makeSubscriber(debug: true);
        $event      = $this->makeEvent(new NotFoundHttpException('sensitive internal detail'));

        $subscriber->onKernelException($event);

        self::assertNull($event->getResponse());
    }

    // ── Domain exceptions ─────────────────────────────────────────────────────

    /** @return iterable<string, array{exception: \Throwable, expectedCode: int}> */
    public static function domainExceptionProvider(): iterable
    {
        yield 'NotFoundException → 404' => ['exception' => new NotFoundException('not found'), 'expectedCode' => 404];
        yield 'ConflictException → 409' => ['exception' => new ConflictException('conflict'), 'expectedCode' => 409];
        yield 'UnauthorizedException → 401' => ['exception' => new UnauthorizedException('unauthorized'), 'expectedCode' => 401];
    }

    #[Test]
    #[DataProvider('domainExceptionProvider')]
    public function domainExceptionIsMappedToHttpStatusCode(\Throwable $exception, int $expectedCode): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent($exception);

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body = $this->decode($response->getContent());

        self::assertSame($expectedCode, $response->getStatusCode());
        self::assertSame('application/problem+json', $response->headers->get('Content-Type'));
        self::assertSame('about:blank', $body['type']);
        self::assertSame($expectedCode, $body['status']);
        self::assertSame(Response::$statusTexts[$expectedCode], $body['title']);
        self::assertSame(Response::$statusTexts[$expectedCode], $body['detail']);
    }

    #[Test]
    public function domainExceptionMessageIsNotExposedInResponse(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent(new NotFoundException('internal message must not leak'));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        self::assertStringNotContainsString('internal message must not leak', (string) $response->getContent());
    }

    #[Test]
    public function domainExceptionIsHandledEvenInDebugMode(): void
    {
        $subscriber = $this->makeSubscriber(debug: true);
        $event      = $this->makeEvent(new NotFoundException('not found'));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        self::assertSame(404, $response->getStatusCode());
    }

    #[Test]
    public function genericExceptionIsNotHandledInDebugMode(): void
    {
        $subscriber = $this->makeSubscriber(debug: true);
        $event      = $this->makeEvent(new \RuntimeException('internal error detail'));

        $subscriber->onKernelException($event);

        self::assertNull($event->getResponse());
    }

    #[Test]
    public function domainExceptionWrappedInMessengerHandlerFailedExceptionIsMapped(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);

        // Simulate Symfony Messenger's HandlerFailedException wrapping a domain exception
        $inner = new ConflictException('email already registered');
        $outer = new class($inner) extends \RuntimeException {
            public function __construct(\Throwable $previous)
            {
                parent::__construct('Handling failed: '.$previous->getMessage(), 0, $previous);
            }
        };

        $event = $this->makeEvent($outer);
        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        self::assertSame(409, $response->getStatusCode());
    }

    // ── Generic exceptions ────────────────────────────────────────────────────

    #[Test]
    public function genericExceptionProduces500WithNoInternalsExposed(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent(new \RuntimeException('internal error detail'));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body = $this->decode($response->getContent());

        self::assertSame(500, $response->getStatusCode());
        self::assertSame('An unexpected error occurred.', $body['detail']);
        self::assertStringNotContainsString('internal error detail', (string) $response->getContent());
    }

    #[Test]
    public function unexpectedExceptionIsLoggedAtErrorLevel(): void
    {
        $logger = $this->createMock(LoggerInterface::class);
        $logger->expects($this->once())
            ->method('error')
            ->with(
                'Unhandled exception',
                self::callback(static function (array $context): bool {
                    return isset($context['exception'], $context['message'], $context['file'], $context['line'], $context['method'], $context['path'])
                        && \RuntimeException::class === $context['exception']
                        && 'boom'                   === $context['message']
                        && 'GET'                    === $context['method']
                        && '/test'                  === $context['path'];
                }),
            );

        $subscriber = $this->makeSubscriber(debug: false, logger: $logger);
        $event      = $this->makeEvent(new \RuntimeException('boom'));

        $subscriber->onKernelException($event);
    }

    #[Test]
    public function httpExceptionDoesNotTriggerLogging(): void
    {
        $logger = $this->createMock(LoggerInterface::class);
        $logger->expects($this->never())->method('error');

        $subscriber = $this->makeSubscriber(debug: false, logger: $logger);
        $subscriber->onKernelException($this->makeEvent(new NotFoundHttpException('not found')));
    }

    #[Test]
    public function domainExceptionDoesNotTriggerLogging(): void
    {
        $logger = $this->createMock(LoggerInterface::class);
        $logger->expects($this->never())->method('error');

        $subscriber = $this->makeSubscriber(debug: false, logger: $logger);
        $subscriber->onKernelException($this->makeEvent(new NotFoundException('not found')));
    }

    // ── Validation errors ─────────────────────────────────────────────────────

    #[Test]
    public function validationFailedExceptionProduces422WithFieldLevelErrors(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent($this->makeValidationException([
            ['field' => 'email', 'message' => 'This value is not a valid email address.'],
            ['field' => 'firstName', 'message' => 'This value should not be blank.'],
        ]));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body = $this->decode($response->getContent());

        self::assertSame(422, $response->getStatusCode());
        self::assertSame('application/problem+json', $response->headers->get('Content-Type'));
        self::assertSame('about:blank', $body['type']);
        self::assertSame(422, $body['status']);
        self::assertSame('Validation failed.', $body['detail']);

        /** @var list<array{field: string, message: string}> $errors */
        $errors = $body['errors'];
        self::assertCount(2, $errors);
        self::assertSame('email', $errors[0]['field']);
        self::assertSame('This value is not a valid email address.', $errors[0]['message']);
        self::assertSame('firstName', $errors[1]['field']);
        self::assertSame('This value should not be blank.', $errors[1]['message']);
    }

    #[Test]
    public function validationFailedExceptionWrappedByMapRequestPayloadProduces422(): void
    {
        // #[MapRequestPayload] wraps ValidationFailedException inside
        // UnprocessableEntityHttpException — the subscriber must walk the chain.
        $validationException = $this->makeValidationException([
            ['field' => 'age', 'message' => 'This value should be of type integer.'],
        ]);
        $httpException = new UnprocessableEntityHttpException(previous: $validationException);

        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent($httpException);

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body = $this->decode($response->getContent());

        self::assertSame(422, $response->getStatusCode());
        self::assertSame('Validation failed.', $body['detail']);

        /** @var list<array{field: string, message: string}> $errors */
        $errors = $body['errors'];
        self::assertCount(1, $errors);
        self::assertSame('age', $errors[0]['field']);
    }

    #[Test]
    public function validationFailedExceptionWithNoViolationsProducesEmptyErrorsArray(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent($this->makeValidationException([]));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body = $this->decode($response->getContent());

        self::assertSame(422, $response->getStatusCode());
        self::assertSame([], $body['errors']);
    }

    #[Test]
    public function validationBodyNeverContainsStackTrace(): void
    {
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent($this->makeValidationException([
            ['field' => 'email', 'message' => 'This value is not a valid email address.'],
        ]));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $raw = (string) $response->getContent();
        self::assertStringNotContainsString('Trace', $raw);
        self::assertStringNotContainsString('.php', $raw);
    }

    #[Test]
    public function acceptsStringableValidationMessage(): void
    {
        $message = new class implements \Stringable {
            public function __toString(): string
            {
                return 'This value is not a valid email address.';
            }
        };
        $subscriber = $this->makeSubscriber(debug: false);
        $event      = $this->makeEvent($this->makeValidationException([
            ['field' => 'email', 'message' => $message],
        ]));

        $subscriber->onKernelException($event);

        $response = $event->getResponse();
        self::assertNotNull($response);
        $body = $this->decode($response->getContent());

        self::assertSame(422, $response->getStatusCode());
        self::assertSame('Validation failed.', $body['detail']);

        /** @var list<array{field: string, message: string}> $errors */
        $errors = $body['errors'];
        self::assertCount(1, $errors);
        self::assertSame('email', $errors[0]['field']);
        self::assertSame('This value is not a valid email address.', $errors[0]['message']);
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    private function makeSubscriber(bool $debug = false, ?LoggerInterface $logger = null): ProblemDetailsExceptionSubscriber
    {
        return new ProblemDetailsExceptionSubscriber($debug, $logger ?? new NullLogger());
    }

    private function makeEvent(\Throwable $exception): ExceptionEvent
    {
        return new ExceptionEvent(
            $this->kernel,
            Request::create('/test'),
            HttpKernelInterface::MAIN_REQUEST,
            $exception,
        );
    }

    /**
     * @param list<array{field: string, message: string|\Stringable}> $violations
     */
    private function makeValidationException(array $violations): ValidationFailedException
    {
        $list = new ConstraintViolationList();

        foreach ($violations as ['field' => $field, 'message' => $message]) {
            $list->add(new ConstraintViolation(
                message: $message,
                messageTemplate: (string) $message,
                parameters: [],
                root: new \stdClass(),
                propertyPath: $field,
                invalidValue: null,
            ));
        }

        return new ValidationFailedException(new \stdClass(), $list);
    }

    /** @return array<string, mixed> */
    private function decode(string|false $content): array
    {
        /** @var array<string, mixed> $result */
        $result = json_decode((string) $content, true, 512, \JSON_THROW_ON_ERROR);

        return $result;
    }
}
