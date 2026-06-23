<?php

declare(strict_types=1);

namespace App\User\Application\Command\RegisterUser;

use App\SharedKernel\Application\Bus\CommandBusInterface;
use App\SharedKernel\Domain\Exception\ConcurrencyException;
use App\User\Application\EventProjection\UpdateUserProjectionMessage;
use App\User\Domain\Aggregate\User;
use App\User\Domain\Exception\EmailAlreadyUsedException;
use App\User\Domain\Repository\EmailEventRepositoryInterface;
use App\User\Domain\Repository\UserEventRepositoryInterface;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\HashedPassword;
use App\User\Domain\ValueObject\UserId;

final readonly class RegisterUserCommandHandler
{
    public function __construct(
        private EmailEventRepositoryInterface $emailRepository,
        private UserEventRepositoryInterface $userRepository,
        private CommandBusInterface $commandBus,
    ) {
    }

    public function __invoke(RegisterUserCommand $command): void
    {
        $emailValue = Email::from($command->email);
        $userId     = new UserId($command->userId);

        $email = $this->emailRepository->load($emailValue);
        $email->reserve($userId);

        try {
            $this->emailRepository->save($email);
        } catch (ConcurrencyException) {
            throw new EmailAlreadyUsedException("Email '{$command->email}' is already registered.");
        }

        $user = User::register($userId, $emailValue, HashedPassword::hash($command->password));

        try {
            $this->userRepository->save($user);
        } catch (\Throwable $e) {
            $email->release($userId);
            $this->emailRepository->save($email);

            throw $e;
        }

        $email->claim($userId);
        $this->emailRepository->save($email);

        $this->commandBus->dispatch(new UpdateUserProjectionMessage($user->id->getValue()));
    }
}
