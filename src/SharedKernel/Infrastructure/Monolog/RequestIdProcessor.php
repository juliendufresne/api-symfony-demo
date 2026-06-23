<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Monolog;

use Monolog\LogRecord;
use Monolog\Processor\ProcessorInterface;
use Symfony\Component\HttpFoundation\RequestStack;

final readonly class RequestIdProcessor implements ProcessorInterface
{
    public function __construct(private RequestStack $requestStack)
    {
    }

    public function __invoke(LogRecord $record): LogRecord
    {
        $request = $this->requestStack->getCurrentRequest();

        if (null === $request) {
            return $record;
        }

        return $record->with(extra: [
            ...$record->extra,
            'request_id' => $request->attributes->getString('_request_id'),
        ]);
    }
}
