<?php

declare(strict_types=1);

namespace App\User\Domain\Repository;

use App\User\Domain\Aggregate\Email;
use App\User\Domain\ValueObject\Email as EmailValue;

interface EmailEventRepositoryInterface
{
    public function load(EmailValue $email): Email;

    public function save(Email $email): void;
}
