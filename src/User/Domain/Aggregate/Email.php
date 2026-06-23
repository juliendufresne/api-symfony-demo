<?php

declare(strict_types=1);

namespace App\User\Domain\Aggregate;

use App\SharedKernel\Domain\AggregateRoot;
use App\SharedKernel\Domain\DomainEvent;
use App\SharedKernel\Domain\Exception\UnknownDomainEventException;
use App\User\Domain\Event\EmailClaimed;
use App\User\Domain\Event\EmailReleased;
use App\User\Domain\Event\EmailReserved;
use App\User\Domain\Exception\EmailAlreadyUsedException;
use App\User\Domain\ValueObject\Email as EmailValue;
use App\User\Domain\ValueObject\UserId;

final class Email extends AggregateRoot
{
    private const string RESERVATION_TTL = '+30 seconds';

    public private(set) EmailValue $email;

    private ?string $userId = null;

    private ?\DateTimeImmutable $reservedUntil = null;

    private EmailStatus $status = EmailStatus::Available;

    public static function create(EmailValue $email): self
    {
        $instance        = new self();
        $instance->email = $email;

        return $instance;
    }

    public function reserve(UserId $userId, ?\DateTimeImmutable $now = null): void
    {
        $now ??= new \DateTimeImmutable();

        if (EmailStatus::Used === $this->status) {
            throw new EmailAlreadyUsedException("Email '{$this->email}' is already in use.");
        }

        if (
            EmailStatus::Reserved === $this->status
            && $this->reservedUntil instanceof \DateTimeImmutable
            && $now <= $this->reservedUntil
        ) {
            throw new EmailAlreadyUsedException("Email '{$this->email}' is already reserved.");
        }

        $this->raise(new EmailReserved(
            aggregateId: $this->email->getValue(),
            userId: $userId->getValue(),
            reservedUntil: new \DateTimeImmutable(self::RESERVATION_TTL),
            occurredAt: new \DateTimeImmutable(),
        ));
    }

    public function release(UserId $userId): void
    {
        if ($this->userId !== $userId->getValue()) {
            return;
        }

        $this->raise(new EmailReleased(
            aggregateId: $this->email->getValue(),
            userId: $userId->getValue(),
            occurredAt: new \DateTimeImmutable(),
        ));
    }

    public function claim(UserId $userId): void
    {
        $this->raise(new EmailClaimed(
            aggregateId: $this->email->getValue(),
            userId: $userId->getValue(),
            occurredAt: new \DateTimeImmutable(),
        ));
    }

    protected function apply(DomainEvent $event): void
    {
        if ($event instanceof EmailReserved) {
            $this->applyEmailReserved($event);

            return;
        }

        if ($event instanceof EmailReleased) {
            $this->applyEmailReleased($event);

            return;
        }

        if ($event instanceof EmailClaimed) {
            $this->applyEmailClaimed($event);

            return;
        }

        throw UnknownDomainEventException::forEvent($event->eventType(), self::class);
    }

    private function applyEmailReserved(EmailReserved $event): void
    {
        $this->email         = EmailValue::from($event->aggregateId());
        $this->userId        = $event->userId;
        $this->reservedUntil = $event->reservedUntil;
        $this->status        = EmailStatus::Reserved;
    }

    private function applyEmailReleased(EmailReleased $event): void
    {
        $this->email         = EmailValue::from($event->aggregateId());
        $this->userId        = null;
        $this->reservedUntil = null;
        $this->status        = EmailStatus::Available;
    }

    private function applyEmailClaimed(EmailClaimed $event): void
    {
        $this->email         = EmailValue::from($event->aggregateId());
        $this->userId        = $event->userId;
        $this->reservedUntil = null;
        $this->status        = EmailStatus::Used;
    }
}
