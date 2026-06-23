<?php

declare(strict_types=1);

namespace App\User\Presentation\Request;

use OpenApi\Attributes as OpenApi;
use Symfony\Component\Validator\Constraints as Assert;

#[OpenApi\Schema(required: ['email', 'password'])]
final class RegisterUserRequest
{
    #[OpenApi\Property(type: 'string', format: 'email', example: 'alice@example.com', default: 'alice@example.com')]
    #[Assert\NotBlank(message: 'The email is required.')]
    #[Assert\Email(message: 'The email address is not valid.')]
    public string $email = '';

    #[OpenApi\Property(type: 'string', example: 'Password1!')]
    #[Assert\NotBlank(message: 'The password is required.')]
    public string $password = '';
}
