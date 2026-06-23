# 305 — Production Tuning: FrankenPHP Worker Count and Memory Limits

## Overview

The default ECS task definition allocates **0.25 vCPU (256 CPU units)** and
**512 MiB memory** — sized for staging/preview cost efficiency. Production
workloads under real traffic require higher values and FrankenPHP worker tuning.

All values are controlled via Terraform variables in
`infra/environments/production/variables.tf` (`cpu`, `memory`) and the
`FRANKENPHP_CONFIG` environment variable or Caddyfile configuration. No
application code changes are required.

---

## ECS Task Sizing

Override the defaults by passing Terraform variables at deploy time or by
changing the defaults in `infra/environments/production/variables.tf`:

```hcl
# infra/environments/production/variables.tf (add if not already present)
variable "cpu" {
  description = "Fargate task CPU units (256 = 0.25 vCPU, 512 = 0.5 vCPU, 1024 = 1 vCPU)"
  type        = number
  default     = 1024  # override from module default of 256
}

variable "memory" {
  description = "Fargate task memory in MiB"
  type        = number
  default     = 2048  # override from module default of 512
}
```

Pass via GitHub Actions:

```yaml
TF_VAR_cpu: 1024
TF_VAR_memory: 2048
```

### Sizing Reference (ARM64 Fargate)

| Scenario       | CPU units | Memory (MiB) | FrankenPHP workers | Req/s (approx) |
| -------------- | --------- | ------------ | ------------------ | -------------- |
| Low traffic    | 512       | 1024         | 2                  | ~20–40         |
| Baseline       | 1024      | 2048         | 4                  | ~60–100        |
| Moderate spike | 2048      | 4096         | 8                  | ~150–250       |
| High spike     | 4096      | 8192         | 16                 | ~400–600       |

> **Note:** These are estimates for a typical Symfony API with ORM queries.
> Profile your specific application under load to determine accurate values.
> Fargate ARM64 (Graviton2) provides ~20% better price-performance than x86.

---

## FrankenPHP Worker Count

FrankenPHP runs PHP in **worker mode** — long-lived processes that handle
multiple requests without restarting. Worker count is the primary performance
lever.

### Rule of thumb

```
workers = vCPU x 4   (I/O-bound workloads with DB queries)
workers = vCPU x 2   (CPU-bound workloads, heavy computation)
```

For a 1 vCPU task: **4 workers** is a safe baseline. Start here and tune under
real load.

### Configuration via Caddyfile

Edit `docker/app/Caddyfile`:

```caddyfile
{
    frankenphp
    order php_server before file_server
}

:8080 {
    root * /app/public
    php_server {
        worker {
            file ./public/index.php
            num 4  # <- tune this; defaults to 2x CPU count if omitted
        }
    }
}
```

Pass `num` as an environment variable for runtime flexibility:

```caddyfile
worker {
    file ./public/index.php
    num {$FRANKENPHP_WORKER_NUM:4}  # default 4, override via env
}
```

Then in the ECS task definition environment (add to `ecs/main.tf` container
definitions or pass via `TF_VAR_*`):

```hcl
{ name = "FRANKENPHP_WORKER_NUM", value = "4" }
```

### Memory per worker

Each PHP worker uses approximately **32–64 MiB** at idle, rising to **64–128
MiB** under load with typical Symfony/Doctrine usage. Factor this into your ECS
task memory allocation:

```
minimum memory = (workers x 64 MiB) + 256 MiB OS/PHP overhead
```

For 4 workers: `(4 x 64) + 256 = 512 MiB` minimum. Set ECS task memory to **2x
that value** to absorb spikes: `1024 MiB`.

---

## Baseline vs Spike Scenarios

### Baseline (steady-state production)

Recommended starting configuration for a production API receiving consistent
traffic (< 50 req/s peak):

| Parameter           | Value      |
| ------------------- | ---------- |
| ECS CPU             | 1024 units |
| ECS Memory          | 2048 MiB   |
| FrankenPHP workers  | 4          |
| ECS replica count   | 2          |
| Auto-scaling target | 70% CPU    |

This configuration handles ~60–100 req/s and auto-scales via
`aws_appautoscaling_policy` (configured in `production/main.tf`) when CPU
exceeds 70%.

### Spike handling

The production environment uses ECS auto-scaling (CPU target 70%, scale-out
cooldown 60s). For traffic spikes:

1. **Vertical** — increase `cpu` and `memory` per task and raise
   `FRANKENPHP_WORKER_NUM`
2. **Horizontal** — auto-scaling adds tasks (up to `max_replica_count`,
   default 4)

For a spike scenario expecting 3–5x baseline traffic:

| Parameter          | Value      |
| ------------------ | ---------- |
| ECS CPU            | 2048 units |
| ECS Memory         | 4096 MiB   |
| FrankenPHP workers | 8          |
| ECS min replicas   | 2          |
| ECS max replicas   | 8          |

Set `max_replica_count = 8` in production variables or via
`TF_VAR_max_replica_count`.

---

## PHP Memory Limit

PHP's `memory_limit` in `php.ini` (or via `PHP_MEMORY_LIMIT` env) must be lower
than the ECS task memory to prevent OOM kills:

```
PHP memory_limit ≤ (ECS task memory - OS overhead) / workers
```

For a 2048 MiB task with 4 workers: `(2048 - 256) / 4 = 448 MiB` maximum per
worker. A safe value is `256M`:

```ini
memory_limit = 256M
```

Set via Dockerfile or environment variable:

```dockerfile
ENV PHP_MEMORY_LIMIT=256M
```

---

## Monitoring

After deploying production sizing, verify with:

- **CloudWatch** -> ECS -> CPU/Memory utilization per service
- **CloudWatch** -> ALB -> `TargetResponseTime` and `HTTPCode_Target_5XX_Count`
- **ECS Exec** for live inspection:
  ```bash
  aws ecs execute-command \
    --cluster <project>-production \
    --task <task-id> \
    --container app \
    --interactive \
    --command "/bin/sh"
  ```

Scale worker count up if CPU utilization is low but response times are high
(workers are the bottleneck). Scale worker count down if memory utilization is
consistently above 80% (workers are consuming too much memory).
