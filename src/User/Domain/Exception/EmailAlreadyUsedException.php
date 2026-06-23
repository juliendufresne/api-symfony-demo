<?php

declare(strict_types=1);

namespace App\User\Domain\Exception;

use App\SharedKernel\Domain\Exception\ConflictException;

final class EmailAlreadyUsedException extends ConflictException
{
}
