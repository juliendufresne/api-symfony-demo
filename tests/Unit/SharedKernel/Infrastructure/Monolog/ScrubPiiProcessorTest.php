<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Monolog;

use App\SharedKernel\Infrastructure\Monolog\ScrubPiiProcessor;
use Monolog\Level;
use Monolog\LogRecord;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class ScrubPiiProcessorTest extends TestCase
{
    private ScrubPiiProcessor $processor;

    protected function setUp(): void
    {
        $this->processor = new ScrubPiiProcessor();
    }

    #[Test]
    public function innocuousContextPassesThroughUnchanged(): void
    {
        $record = $this->makeRecord(context: ['user_id' => 'abc123', 'action' => 'login']);

        $result = ($this->processor)($record);

        self::assertSame(['user_id' => 'abc123', 'action' => 'login'], $result->context);
    }

    /** @param array<string, mixed> $context */
    #[Test]
    #[DataProvider('sensitiveKeyProvider')]
    public function sensitiveContextKeyIsRedacted(array $context, string $key): void
    {
        $record = $this->makeRecord(context: $context);

        $result = ($this->processor)($record);

        self::assertSame('[REDACTED]', $result->context[$key]);
    }

    /** @return iterable<string, array{context: array<string, mixed>, key: string}> */
    public static function sensitiveKeyProvider(): iterable
    {
        yield 'password' => ['context' => ['password' => 'secret123'], 'key' => 'password'];
        yield 'Authorization' => ['context' => ['Authorization' => 'Bearer tok'], 'key' => 'Authorization'];
        yield 'jwt' => ['context' => ['jwt' => 'eyJhb...'], 'key' => 'jwt'];
        yield 'api_key' => ['context' => ['api_key' => 'key-abc'], 'key' => 'api_key'];
        yield 'token' => ['context' => ['token' => 'abc'], 'key' => 'token'];
        yield 'secret' => ['context' => ['secret' => 'very-secret'], 'key' => 'secret'];
        yield 'access_token' => ['context' => ['access_token' => 'at-xyz'], 'key' => 'access_token'];
        yield 'credentials' => ['context' => ['credentials' => 'user:pass'], 'key' => 'credentials'];
    }

    #[Test]
    public function sensitiveKeyIsRedactedCaseInsensitively(): void
    {
        $record = $this->makeRecord(context: ['PASSWORD' => 'hunter2', 'AUTHORIZATION' => 'Bearer x']);

        $result = ($this->processor)($record);

        self::assertSame('[REDACTED]', $result->context['PASSWORD']);
        self::assertSame('[REDACTED]', $result->context['AUTHORIZATION']);
    }

    #[Test]
    public function nestedSensitiveKeysAreRedacted(): void
    {
        $record = $this->makeRecord(context: [
            'request' => [
                'body'    => ['password' => 's3cr3t', 'email' => 'alice@example.com'],
                'headers' => ['Authorization' => 'Bearer xyz'],
            ],
        ]);

        $result  = ($this->processor)($record);
        $request = $result->context['request'];
        self::assertIsArray($request);
        $body    = $request['body'];
        $headers = $request['headers'];
        self::assertIsArray($body);
        self::assertIsArray($headers);

        self::assertSame('[REDACTED]', $body['password']);
        self::assertSame('alice@example.com', $body['email']);
        self::assertSame('[REDACTED]', $headers['Authorization']);
    }

    #[Test]
    public function extraFieldIsAlsoScrubbed(): void
    {
        $record = $this->makeRecord(extra: ['token' => 'tok-abc', 'route' => '/v1/users']);

        $result = ($this->processor)($record);

        self::assertSame('[REDACTED]', $result->extra['token']);
        self::assertSame('/v1/users', $result->extra['route']);
    }

    #[Test]
    public function nonArrayValuesArePassedThrough(): void
    {
        $record = $this->makeRecord(context: ['count' => 42, 'active' => true, 'label' => null]);

        $result = ($this->processor)($record);

        self::assertSame(42, $result->context['count']);
        self::assertTrue($result->context['active']);
        self::assertNull($result->context['label']);
    }

    /**
     * @param array<mixed> $context
     * @param array<mixed> $extra
     */
    private function makeRecord(array $context = [], array $extra = []): LogRecord
    {
        return new LogRecord(
            datetime: new \DateTimeImmutable(),
            channel: 'test',
            level: Level::Info,
            message: 'test message',
            context: $context,
            extra: $extra,
        );
    }
}
