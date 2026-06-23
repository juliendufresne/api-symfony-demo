<?php

declare(strict_types=1);

namespace App\Tests\Unit\User\Application\Command\RegisterUser;

use App\SharedKernel\Application\Bus\CommandBusInterface;
use App\SharedKernel\Domain\Exception\ConcurrencyException;
use App\User\Application\Command\RegisterUser\RegisterUserCommand;
use App\User\Application\Command\RegisterUser\RegisterUserCommandHandler;
use App\User\Application\EventProjection\UpdateUserProjectionMessage;
use App\User\Domain\Aggregate\Email as EmailAggregate;
use App\User\Domain\Event\EmailClaimed;
use App\User\Domain\Event\EmailReleased;
use App\User\Domain\Event\EmailReserved;
use App\User\Domain\Exception\EmailAlreadyUsedException;
use App\User\Domain\Repository\EmailEventRepositoryInterface;
use App\User\Domain\Repository\UserEventRepositoryInterface;
use App\User\Domain\ValueObject\Email as EmailValue;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class RegisterUserCommandHandlerTest extends TestCase
{
    private const UUID  = '00000000-0000-7000-8000-000000000010';
    private const EMAIL = 'new@example.com';

    #[Test]
    public function itRegistersUserAndClaimsEmail(): void
    {
        $emailAggregate = $this->freshEmailAggregate();

        $emailRepository = $this->createMock(EmailEventRepositoryInterface::class);
        $emailRepository
            ->expects(self::once())
            ->method('load')
            ->willReturn($emailAggregate);

        $saveCallCount  = 0;
        $capturedEvents = [];
        $emailRepository
            ->expects(self::exactly(2))
            ->method('save')
            ->willReturnCallback(static function (EmailAggregate $agg) use (&$saveCallCount, &$capturedEvents): void {
                $capturedEvents[++$saveCallCount] = $agg->pullPendingEvents();
            });

        $userRepository = $this->createMock(UserEventRepositoryInterface::class);
        $userRepository->expects(self::once())->method('save');

        $commandBus = $this->createMock(CommandBusInterface::class);
        $commandBus
            ->expects(self::once())
            ->method('dispatch')
            ->with(self::isInstanceOf(UpdateUserProjectionMessage::class));

        $handler = new RegisterUserCommandHandler($emailRepository, $userRepository, $commandBus);
        ($handler)($this->command());

        self::assertCount(1, $capturedEvents[1]);
        self::assertInstanceOf(EmailReserved::class, $capturedEvents[1][0]);
        self::assertCount(1, $capturedEvents[2]);
        self::assertInstanceOf(EmailClaimed::class, $capturedEvents[2][0]);
    }

    #[Test]
    public function itThrowsEmailAlreadyUsedExceptionOnConcurrencyException(): void
    {
        $emailAggregate = $this->freshEmailAggregate();

        $emailRepository = self::createStub(EmailEventRepositoryInterface::class);
        $emailRepository->method('load')->willReturn($emailAggregate);
        $emailRepository->method('save')->willThrowException(new ConcurrencyException('conflict'));

        $userRepository = $this->createMock(UserEventRepositoryInterface::class);
        $userRepository->expects(self::never())->method('save');

        $commandBus = $this->createMock(CommandBusInterface::class);
        $commandBus->expects(self::never())->method('dispatch');

        $this->expectException(EmailAlreadyUsedException::class);

        $handler = new RegisterUserCommandHandler($emailRepository, $userRepository, $commandBus);
        ($handler)($this->command());
    }

    #[Test]
    public function itReleasesEmailAndRethrowsWhenUserSaveFails(): void
    {
        $emailAggregate = $this->freshEmailAggregate();

        $saveCallCount    = 0;
        $secondSaveEvents = null;
        $emailRepository  = $this->createMock(EmailEventRepositoryInterface::class);
        $emailRepository->method('load')->willReturn($emailAggregate);
        $emailRepository
            ->expects(self::exactly(2))
            ->method('save')
            ->willReturnCallback(static function (EmailAggregate $agg) use (&$saveCallCount, &$secondSaveEvents): void {
                ++$saveCallCount;
                if (2 === $saveCallCount) {
                    $secondSaveEvents = $agg->pullPendingEvents();
                } else {
                    $agg->pullPendingEvents();
                }
            });

        $userRepository = self::createStub(UserEventRepositoryInterface::class);
        $userRepository->method('save')->willThrowException(new \RuntimeException('user save failed'));

        $commandBus = $this->createMock(CommandBusInterface::class);
        $commandBus->expects(self::never())->method('dispatch');

        $handler = new RegisterUserCommandHandler($emailRepository, $userRepository, $commandBus);

        try {
            ($handler)($this->command());
            self::fail('Expected RuntimeException was not thrown.');
        } catch (\RuntimeException $e) {
            self::assertSame('user save failed', $e->getMessage());
        }

        self::assertIsArray($secondSaveEvents);
        self::assertCount(1, $secondSaveEvents);
        self::assertInstanceOf(EmailReleased::class, $secondSaveEvents[0]);
    }

    private function command(): RegisterUserCommand
    {
        return new RegisterUserCommand(self::UUID, self::EMAIL, 'password');
    }

    private function freshEmailAggregate(): EmailAggregate
    {
        return EmailAggregate::create(EmailValue::from(self::EMAIL));
    }
}
