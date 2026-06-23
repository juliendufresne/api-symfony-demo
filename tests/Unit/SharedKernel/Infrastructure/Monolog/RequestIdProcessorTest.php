<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Monolog;

use App\SharedKernel\Infrastructure\Monolog\RequestIdProcessor;
use Monolog\Level;
use Monolog\LogRecord;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\RequestStack;

final class RequestIdProcessorTest extends TestCase
{
    #[Test]
    public function recordPassesThroughUnchangedWithNoCurrentRequest(): void
    {
        $stack     = new RequestStack();
        $processor = new RequestIdProcessor($stack);
        $record    = $this->makeRecord();

        $result = $processor($record);

        self::assertArrayNotHasKey('request_id', $result->extra);
    }

    #[Test]
    public function requestIdFromAttributesIsInjectedIntoExtra(): void
    {
        $request = Request::create('/test');
        $request->attributes->set('_request_id', 'abc-123');

        $stack = new RequestStack();
        $stack->push($request);

        $processor = new RequestIdProcessor($stack);
        $record    = $this->makeRecord();

        $result = $processor($record);

        self::assertSame('abc-123', $result->extra['request_id']);
    }

    #[Test]
    public function existingExtraFieldsArePreserved(): void
    {
        $request = Request::create('/test');
        $request->attributes->set('_request_id', 'req-xyz');

        $stack = new RequestStack();
        $stack->push($request);

        $processor = new RequestIdProcessor($stack);
        $record    = $this->makeRecord(extra: ['environment' => 'test']);

        $result = $processor($record);

        self::assertSame('test', $result->extra['environment']);
        self::assertSame('req-xyz', $result->extra['request_id']);
    }

    #[Test]
    public function emptyRequestIdAttributeResultsInEmptyString(): void
    {
        $request = Request::create('/test');

        $stack = new RequestStack();
        $stack->push($request);

        $processor = new RequestIdProcessor($stack);
        $result    = $processor($this->makeRecord());

        self::assertSame('', $result->extra['request_id']);
    }

    /** @param array<mixed> $extra */
    private function makeRecord(array $extra = []): LogRecord
    {
        return new LogRecord(
            datetime: new \DateTimeImmutable(),
            channel: 'test',
            level: Level::Info,
            message: 'test message',
            context: [],
            extra: $extra,
        );
    }
}
