<?php

declare(strict_types=1);

use Symfony\Component\Dotenv\Dotenv;

require dirname(__DIR__).'/vendor/autoload.php';

// Load .env so PHPStan's Symfony extension can resolve %env(...)% parameters
// from the DI container XML (e.g. DB_SCHEMA, DATABASE_URL, JWT_* vars).
// The POSTGRES_* vars needed for interpolation are already in the container
// environment from docker/.env.
(new Dotenv())->bootEnv(dirname(__DIR__).'/.env');

$env = getenv('APP_ENV');

// App_KernelDevDebugContainer.xml assumes the default App namespace.
// If the generated project uses a different root namespace, update these filenames to match.
$xmlContainerFile = 'dev' === $env
    ? dirname(__DIR__).'/var/cache/dev/App_KernelDevDebugContainer.xml'
    : dirname(__DIR__).'/var/cache/test/App_KernelTestDebugContainer.xml';

if (!file_exists($xmlContainerFile)) {
    $message = implode(
        \PHP_EOL,
        [
            'phpstan depends on the meta information the symfony dependency injection that the compiler pass writes',
            sprintf('The meta xml file could not be found: %s', $xmlContainerFile),
            sprintf('To compile the container do a cache:clear in the current env (%s) with debug: true!', $env),
        ],
    );

    throw new RuntimeException($message);
}

return [
    'parameters' => [
        'symfony' => [
            'containerXmlPath' => $xmlContainerFile,
        ],
    ],
];
