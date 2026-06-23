<?php

declare(strict_types=1);

namespace App\User\Domain\Aggregate;

use App\SharedKernel\Domain\AggregateRoot;
use App\SharedKernel\Domain\DomainEvent;
use App\SharedKernel\Domain\Exception\UnknownDomainEventException;
use App\User\Domain\Event\UserRegistered;
use App\User\Domain\ValueObject\Email;
use App\User\Domain\ValueObject\HashedPassword;
use App\User\Domain\ValueObject\UserId;

final class User extends AggregateRoot
{
    public private(set) UserId $id;

    public private(set) Email $email;

    public private(set) HashedPassword $passwordHash;

    public private(set) \DateTimeImmutable $createdAt;

    public static function register(UserId $id, Email $email, HashedPassword $passwordHash): self
    {
        $user = new self();
        $user->raise(new UserRegistered(
            aggregateId: $id->getValue(),
            email: $email->getValue(),
            passwordHash: $passwordHash->getValue(),
            occurredAt: new \DateTimeImmutable(),
        ));

        return $user;
    }

    public function verifyPassword(string $plain): bool
    {
        return $this->passwordHash->verify($plain);
    }

    protected function apply(DomainEvent $event): void
    {
        if ($event instanceof UserRegistered) {
            $this->applyUserRegistered($event);

            return;
        }

        throw UnknownDomainEventException::forEvent($event->eventType(), self::class);
    }

    private function applyUserRegistered(UserRegistered $event): void
    {
        $this->id           = new UserId($event->aggregateId());
        $this->email        = Email::from($event->email);
        $this->passwordHash = HashedPassword::fromHash($event->passwordHash);
        $this->createdAt    = $event->occurredAt();
    }
}
