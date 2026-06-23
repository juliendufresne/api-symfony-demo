<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Monolog;

use Monolog\LogRecord;
use Monolog\Processor\ProcessorInterface;

final readonly class ScrubPiiProcessor implements ProcessorInterface
{
    private const array SENSITIVE_TOKENS = [
        'password', 'passwd', 'pass', 'secret', 'token',
        'api_key', 'apikey', 'api_secret', 'access_token',
        'refresh_token', 'authorization', 'auth', 'jwt',
        'credentials',
    ];

    public function __invoke(LogRecord $record): LogRecord
    {
        return $record->with(
            context: $this->scrub($record->context),
            extra: $this->scrub($record->extra),
        );
    }

    /**
     * @param array<mixed> $data
     *
     * @return array<mixed>
     */
    private function scrub(array $data): array
    {
        $result = [];

        foreach ($data as $key => $value) {
            if ($this->isSensitiveKey((string) $key)) {
                $result[$key] = '[REDACTED]';
            } elseif (\is_array($value)) {
                $result[$key] = $this->scrub($value);
            } else {
                $result[$key] = $value;
            }
        }

        return $result;
    }

    private function isSensitiveKey(string $key): bool
    {
        $lower = strtolower($key);

        foreach (self::SENSITIVE_TOKENS as $token) {
            if (str_contains($lower, $token)) {
                return true;
            }
        }

        return false;
    }
}
