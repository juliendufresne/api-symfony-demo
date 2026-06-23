<?php

declare(strict_types=1);

$finder = new PhpCsFixer\Finder()
    ->in(dirname(__DIR__))
    ->exclude('var')
    ->notPath([
        'config/bundles.php',
        'config/reference.php',
    ])
;

return new PhpCsFixer\Config()
    ->setRiskyAllowed(true)
    ->setRules([
        '@Symfony'               => true,
        '@Symfony:risky'         => true,
        'strict_param'           => true,
        'declare_strict_types'   => true,
        'binary_operator_spaces' => [
            'default' => 'align_single_space_minimal',
        ],
    ])
    ->setFinder($finder)
    ->setCacheFile(dirname(__DIR__).'/var/cache/.php-cs-fixer.cache');
