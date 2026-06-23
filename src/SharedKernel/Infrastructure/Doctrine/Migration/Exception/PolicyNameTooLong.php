<?php

declare(strict_types=1);

namespace App\SharedKernel\Infrastructure\Doctrine\Migration\Exception;

final class PolicyNameTooLong extends \LogicException
{
    public static function forPolicy(string $policy): self
    {
        return new self(\sprintf(
            'Policy name "%s" exceeds 63 bytes. Policies are prefixed with "app_user_" and PostgreSQL silently truncates names longer than 63 bytes (NAMEDATALEN - 1), which can cause two distinct policies to share the same name and lead to conflicts. Shorten the policy name.',
            $policy,
        ));
    }
}
