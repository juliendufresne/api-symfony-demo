<?php

declare(strict_types=1);

namespace App\User\Infrastructure\Doctrine;

use App\SharedKernel\Application\EventStore\EventStoreInterface;
use App\User\Domain\Aggregate\Email;
use App\User\Domain\Repository\EmailEventRepositoryInterface;
use App\User\Domain\ValueObject\Email as EmailValue;

final readonly class DoctrineEmailEventRepository implements EmailEventRepositoryInterface
{
    public function __construct(private EventStoreInterface $eventStore)
    {
    }

    public function load(EmailValue $email): Email
    {
        $events = $this->eventStore->loadEvents('email', $email->getValue());

        if ([] === $events) {
            return Email::create($email);
        }

        return Email::reconstitute($events);
    }

    public function save(Email $email): void
    {
        $events = $email->pullPendingEvents();

        if ([] === $events) {
            return;
        }

        $this->eventStore->append('email', $email->email->getValue(), $email->version, $events);
        $email->advanceVersion(\count($events));
    }
}
