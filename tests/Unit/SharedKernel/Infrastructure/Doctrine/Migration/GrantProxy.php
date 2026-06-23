<?php

declare(strict_types=1);

namespace App\Tests\Unit\SharedKernel\Infrastructure\Doctrine\Migration;

use App\SharedKernel\Infrastructure\Doctrine\Migration\ColumnPrivilege;
use App\SharedKernel\Infrastructure\Doctrine\Migration\RlsPolicyCommand;
use App\SharedKernel\Infrastructure\Doctrine\Migration\RlsPolicyType;
use App\SharedKernel\Infrastructure\Doctrine\Migration\TablePrivilege;

interface GrantProxy
{
    public function callEnableRowLevelSecurity(string $table): void;

    public function callDisableRowLevelSecurity(string $table): void;

    public function callCreatePolicy(
        string $table,
        string $policy,
        RlsPolicyType $type,
        RlsPolicyCommand $command,
        ?string $usingExpression = null,
        ?string $checkExpression = null,
    ): void;

    public function callDropPolicy(string $table, string $policy): void;

    /** @param array<string, list<ColumnPrivilege>> $columnPrivileges */
    public function callGrantColumnLevelPrivilegesOnTable(string $table, array $columnPrivileges): void;

    /** @param array<string, list<ColumnPrivilege>> $columnPrivileges */
    public function callRevokeColumnLevelPrivilegesOnTable(string $table, array $columnPrivileges): void;

    public function callGrantTableLevelPrivileges(string $table, TablePrivilege ...$privileges): void;

    public function callRevokeTableLevelPrivileges(string $table, TablePrivilege ...$privileges): void;

    public function callGrantSequencePrivileges(string $table, string $column): void;

    public function callRevokeSequencePrivileges(string $table, string $column): void;

    public function callGrantFunctionPrivileges(string $function): void;

    public function callRevokeFunctionPrivileges(string $function): void;
}
