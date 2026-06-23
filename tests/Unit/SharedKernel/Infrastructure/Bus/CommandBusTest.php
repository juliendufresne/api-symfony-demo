<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Bus;

use App\SharedKernel\Infrastructure\Bus\CommandBus;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;
use Symfony\Component\Messenger\Envelope;
use Symfony\Component\Messenger\MessageBusInterface;

final class CommandBusTest extends TestCase
{
    #[Test]
    public function dispatchForwardsCommandToMessageBus(): void
    {
        $command  = new \stdClass();
        $envelope = new Envelope($command);

        $bus = $this->createMock(MessageBusInterface::class);
        $bus->expects(self::once())
            ->method('dispatch')
            ->with($command)
            ->willReturn($envelope);

        $commandBus = new CommandBus($bus);
        $commandBus->dispatch($command);
    }
}
