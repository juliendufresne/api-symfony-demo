<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\EventSubscriber;

use App\SharedKernel\Domain\Exception\ConflictException;
use App\SharedKernel\Domain\Exception\NotFoundException;
use App\SharedKernel\Domain\Exception\UnauthorizedException;
use Psr\Log\LoggerInterface;
use Symfony\Component\EventDispatcher\EventSubscriberInterface;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Event\ExceptionEvent;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Symfony\Component\HttpKernel\KernelEvents;
use Symfony\Component\Validator\Exception\ValidationFailedException;

final readonly class ProblemDetailsExceptionSubscriber implements EventSubscriberInterface
{
    private const array DOMAIN_HTTP_CODES = [
        NotFoundException::class     => Response::HTTP_NOT_FOUND,
        ConflictException::class     => Response::HTTP_CONFLICT,
        UnauthorizedException::class => Response::HTTP_UNAUTHORIZED,
    ];

    public function __construct(private bool $debug, private LoggerInterface $logger)
    {
    }

    public static function getSubscribedEvents(): array
    {
        return [
            KernelEvents::EXCEPTION => ['onKernelException', 10],
        ];
    }

    public function onKernelException(ExceptionEvent $event): void
    {
        $exception = $event->getThrowable();

        // Validation errors take priority: walk the chain for a ValidationFailedException
        // produced either directly or wrapped by #[MapRequestPayload].
        $validationErrors = $this->extractValidationErrors($exception);

        if (null !== $validationErrors) {
            $statusCode = Response::HTTP_UNPROCESSABLE_ENTITY;
            $body       = [
                'type'   => 'about:blank',
                'title'  => Response::$statusTexts[$statusCode],
                'status' => $statusCode,
                'detail' => 'Validation failed.',
                'errors' => $validationErrors,
            ];
            $event->setResponse(new JsonResponse($body, $statusCode, [
                'Content-Type' => 'application/problem+json',
            ]));

            return;
        }

        // Map known domain exceptions to their HTTP status codes.
        // Walk the full chain to handle wrapping by Symfony Messenger's HandlerFailedException.
        // Domain exceptions always produce well-typed responses, even in debug mode.
        foreach (self::DOMAIN_HTTP_CODES as $class => $code) {
            if (null !== $this->findInChain($exception, $class)) {
                $statusCode = $code;
                $body       = [
                    'type'   => 'about:blank',
                    'title'  => Response::$statusTexts[$statusCode] ?? 'Error',
                    'status' => $statusCode,
                    'detail' => Response::$statusTexts[$statusCode] ?? 'Error',
                ];
                $event->setResponse(new JsonResponse($body, $statusCode, [
                    'Content-Type' => 'application/problem+json',
                ]));

                return;
            }
        }

        // For unexpected exceptions in debug mode, let Symfony handle them with full details.
        if ($this->debug) {
            return;
        }

        if ($exception instanceof HttpExceptionInterface) {
            $statusCode = $exception->getStatusCode();
            $detail     = Response::$statusTexts[$statusCode] ?? 'Error';
        } else {
            $statusCode = Response::HTTP_INTERNAL_SERVER_ERROR;
            $detail     = 'An unexpected error occurred.';

            $this->logger->error('Unhandled exception', [
                'exception' => $exception::class,
                'message'   => $exception->getMessage(),
                'file'      => $exception->getFile(),
                'line'      => $exception->getLine(),
                'method'    => $event->getRequest()->getMethod(),
                'path'      => $event->getRequest()->getPathInfo(),
            ]);
        }

        $body = [
            'type'   => 'about:blank',
            'title'  => Response::$statusTexts[$statusCode] ?? 'Error',
            'status' => $statusCode,
            'detail' => $detail,
        ];

        $response = new JsonResponse($body, $statusCode, [
            'Content-Type' => 'application/problem+json',
        ]);

        if ($exception instanceof HttpExceptionInterface) {
            $response->headers->add($exception->getHeaders());
        }

        $event->setResponse($response);
    }

    /**
     * Walks the full exception chain (via getPrevious) looking for an exception of the given class.
     *
     * @param class-string $class
     */
    private function findInChain(\Throwable $exception, string $class): ?\Throwable
    {
        $current = $exception;

        while (null !== $current) {
            if ($current instanceof $class) {
                return $current;
            }

            $current = $current->getPrevious();
        }

        return null;
    }

    /**
     * Walks the full exception chain looking for a ValidationFailedException
     * (thrown directly or wrapped inside an HttpException by #[MapRequestPayload]).
     *
     * Two-tier validation contract:
     *   - Symfony Validator handles structural constraints only: presence, type,
     *     format (e.g. #[NotBlank], #[Uuid], #[Email]).
     *   - Business invariants (age ≥ 18, weight > 0, …) are the domain's
     *     responsibility and produce separate domain exceptions.
     *
     * @return list<array{field: string, message: string}>|null
     */
    private function extractValidationErrors(\Throwable $exception): ?array
    {
        $current = $exception;

        while (null !== $current) {
            if ($current instanceof ValidationFailedException) {
                $errors = [];

                foreach ($current->getViolations() as $violation) {
                    $errors[] = [
                        'field'   => $violation->getPropertyPath(),
                        'message' => (string) $violation->getMessage(),
                    ];
                }

                return $errors;
            }

            $current = $current->getPrevious();
        }

        return null;
    }
}
