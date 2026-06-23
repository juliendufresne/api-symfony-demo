# External HTTP Clients

> **Status:** No outbound HTTP integrations exist yet. This guide defines the
> pattern to follow when the first one is introduced.

## When this applies

Any time the application calls a third-party HTTP API — a payment gateway, an
email provider, a geocoding service, a notification webhook, etc. — the
integration must follow this pattern to keep the domain free of HTTP concerns
and to make the adapter testable without live network access.

---

## Hexagonal structure

```
src/{Context}/
├── Application/
│   └── Port/
│       └── {ServiceName}ClientInterface.php   ← Port
└── Infrastructure/
    └── Http/
        └── {ServiceName}HttpClient.php         ← Adapter
```

### The Port

Lives in the `Application` layer. Defines the contract in domain terms — no
HTTP verbs, no status codes, no `ResponseInterface` types. The domain only sees
the result or a typed domain exception.

```php
<?php

declare(strict_types=1);

namespace App\Notification\Application\Port;

use App\Notification\Domain\Exception\NotificationFailedException;
use App\Notification\Domain\ValueObject\RecipientEmail;

interface SmsClientInterface
{
    /** @throws NotificationFailedException */
    public function send(RecipientEmail $to, string $body): void;
}
```

### The Adapter

Lives in the `Infrastructure/Http/` layer. Injects Symfony's
`HttpClientInterface`. Translates HTTP responses and exceptions to domain
exceptions before they leave the adapter — nothing HTTP-shaped must cross the
Port.

```php
<?php

declare(strict_types=1);

namespace App\Notification\Infrastructure\Http;

use App\Notification\Application\Port\SmsClientInterface;
use App\Notification\Domain\Exception\NotificationFailedException;
use App\Notification\Domain\ValueObject\RecipientEmail;
use Symfony\Contracts\HttpClient\Exception\TransportExceptionInterface;
use Symfony\Contracts\HttpClient\HttpClientInterface;

final readonly class TwilioSmsClient implements SmsClientInterface
{
    public function __construct(
        private HttpClientInterface $httpClient,
        private string $accountSid,
        private string $authToken,
        private string $fromNumber,
    ) {}

    public function send(RecipientEmail $to, string $body): void
    {
        try {
            $response = $this->httpClient->request('POST', sprintf(
                'https://api.twilio.com/2010-04-01/Accounts/%s/Messages.json',
                $this->accountSid,
            ), [
                'auth_basic' => [$this->accountSid, $this->authToken],
                'body'       => [
                    'From' => $this->fromNumber,
                    'To'   => $to->getValue(),
                    'Body' => $body,
                ],
            ]);

            $status = $response->getStatusCode();
        } catch (TransportExceptionInterface $e) {
            throw new NotificationFailedException('SMS transport error: network failure', previous: $e);
        }

        if ($status >= 400) {
            throw new NotificationFailedException(sprintf('SMS provider rejected the request (HTTP %d)', $status));
        }
    }
}
```

### Runtime dependency

`symfony/http-client` belongs in `require` (not `require-dev`), because the
adapter ships to production:

```bash
composer require symfony/http-client
```

---

## Contract tests

A **contract test** is an integration test that verifies the adapter's
behaviour against a mocked HTTP server — no live network, no third-party
account, no environment variables. It answers: _does the adapter send the right
request, and does it handle every response correctly?_

### Location

```
tests/Integration/{Context}/Infrastructure/Http/{ServiceName}HttpClientTest.php
```

### What to assert

1. **Happy path** — correct HTTP method, URL, headers, and body are sent;
   the domain result is what the caller expects.
2. **Provider error** (4xx / 5xx) — the adapter throws the right domain
   exception, not an HTTP exception.
3. **Network failure** (`TransportExceptionInterface`) — the adapter wraps it
   in the right domain exception.
4. **Unexpected status** — any status not explicitly handled is mapped to a
   safe fallback domain exception.

### Example test

```php
<?php

declare(strict_types=1);

namespace App\Tests\Integration\Notification\Infrastructure\Http;

use App\Notification\Domain\Exception\NotificationFailedException;
use App\Notification\Domain\ValueObject\RecipientEmail;
use App\Notification\Infrastructure\Http\TwilioSmsClient;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\HttpClient\MockHttpClient;
use Symfony\Component\HttpClient\Response\MockResponse;

final class TwilioSmsClientTest extends TestCase
{
    #[Test]
    public function itSendsTheCorrectRequest(): void
    {
        $mockClient = new MockHttpClient(function (string $method, string $url, array $options): MockResponse {
            self::assertSame('POST', $method);
            self::assertStringContainsString('Accounts/AC123/Messages.json', $url);
            self::assertArrayHasKey('body', $options);
            self::assertStringContainsString('To=%2B15550001111', $options['body']);

            return new MockResponse('{"sid":"SM1"}', ['http_code' => 201]);
        });

        $client = new TwilioSmsClient($mockClient, 'AC123', 'token', '+15559999999');
        $client->send(new RecipientEmail('+15550001111'), 'Hello');

        // No exception = success
        $this->addToAssertionCount(1);
    }

    #[Test]
    public function itThrowsOnProviderError(): void
    {
        $mockClient = new MockHttpClient(new MockResponse('{"code":21211}', ['http_code' => 400]));
        $client     = new TwilioSmsClient($mockClient, 'AC123', 'token', '+15559999999');

        $this->expectException(NotificationFailedException::class);
        $client->send(new RecipientEmail('+15550001111'), 'Hello');
    }

    #[Test]
    public function itThrowsOnNetworkFailure(): void
    {
        $mockClient = new MockHttpClient(new MockResponse('', ['error' => 'Connection timed out']));
        $client     = new TwilioSmsClient($mockClient, 'AC123', 'token', '+15559999999');

        $this->expectException(NotificationFailedException::class);
        $client->send(new RecipientEmail('+15550001111'), 'Hello');
    }
}
```

### What NOT to do

- Do not mock the Port interface (`SmsClientInterface`) in unit tests and call
  it a contract test. You would be testing nothing.
- Do not make real HTTP calls in tests — they are slow, flaky, and require
  credentials.
- Do not let `HttpException` or `TransportExceptionInterface` propagate out of
  the adapter — they must be caught and wrapped in a domain exception.

---

## DI wiring

Register the adapter in `config/services.yaml` with named arguments for the
credentials (injected from environment variables):

```yaml
App\Notification\Infrastructure\Http\TwilioSmsClient:
  arguments:
    $accountSid: '%env(TWILIO_ACCOUNT_SID)%'
    $authToken: '%env(TWILIO_AUTH_TOKEN)%'
    $fromNumber: '%env(TWILIO_FROM_NUMBER)%'
```

Bind the Port to the implementation:

```yaml
App\Notification\Application\Port\SmsClientInterface:
  alias: App\Notification\Infrastructure\Http\TwilioSmsClient
```

---

## Checklist when adding an integration

- [ ] Port interface defined in `Application/Port/`
- [ ] Adapter in `Infrastructure/Http/` using `HttpClientInterface`
- [ ] `symfony/http-client` in `require`
- [ ] All HTTP exceptions caught and re-thrown as domain exceptions
- [ ] Explicit connect and read timeouts configured on the HTTP client
- [ ] Contract test covering happy path, 4xx/5xx, and network failure
- [ ] Credentials in environment variables (documented in `.env` and SSM)
- [ ] Circuit breaker / retry policy evaluated (see §18 infrastructure checklist)
- [ ] Rate limits of the provider documented
