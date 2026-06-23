terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.40"
    }
  }
}

# ── Locals ────────────────────────────────────────────────────────────────────
# Staging/production pass Secrets Manager ARNs (from the RDS module) for automatic
# rotation. Preview environments leave these empty and fall back to SSM parameters.

locals {
  db_url_valueFrom       = var.db_url_secret_arn != "" ? var.db_url_secret_arn : var.db_url_parameter_arn
  admin_db_url_valueFrom = var.admin_db_url_secret_arn != "" ? var.admin_db_url_secret_arn : var.admin_db_url_parameter_arn
}

# ── ECS Cluster ───────────────────────────────────────────────────────────────

resource "aws_ecs_cluster" "main" {
  name = "${var.project_name}-${var.environment}"

  # Container Insights disabled by default (cost saving; enable per-environment if needed)
  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  configuration {
    execute_command_configuration {
      logging = "OVERRIDE"
      log_configuration {
        cloud_watch_log_group_name = aws_cloudwatch_log_group.ecs_exec.name
      }
    }
  }

  tags = {
    Name        = "${var.project_name}-${var.environment}"
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name = aws_ecs_cluster.main.name

  capacity_providers = var.use_spot ? ["FARGATE_SPOT", "FARGATE"] : ["FARGATE"]

  dynamic "default_capacity_provider_strategy" {
    for_each = var.use_spot ? [
      { provider = "FARGATE_SPOT", weight = 1, base = 0 },
      { provider = "FARGATE", weight = 0, base = 0 },
    ] : [{ provider = "FARGATE", weight = 1, base = 0 }]

    content {
      capacity_provider = default_capacity_provider_strategy.value.provider
      weight            = default_capacity_provider_strategy.value.weight
      base              = default_capacity_provider_strategy.value.base
    }
  }
}

# ── CloudWatch Log Groups ─────────────────────────────────────────────────────

resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${var.project_name}/${var.environment}"
  retention_in_days = var.log_retention_days

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ECS Exec audit log group — every execute-command session is written here.
resource "aws_cloudwatch_log_group" "ecs_exec" {
  name              = "/ecs/${var.project_name}/${var.environment}/exec"
  retention_in_days = var.log_retention_days

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── IAM: Task Execution Role ──────────────────────────────────────────────────

data "aws_iam_policy_document" "ecs_task_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "task_execution" {
  name               = "${var.project_name}-${var.environment}-ecs-exec"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# Task role — assumed by the running container (not the ECS agent).
# Grants ECS Exec (SSM messages) so operators can shell into tasks via
# `aws ecs execute-command` for debugging and log inspection.
resource "aws_iam_role" "task" {
  name               = "${var.project_name}-${var.environment}-ecs-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_iam_role_policy" "ecs_exec" {
  name = "${var.project_name}-${var.environment}-ecs-exec-policy"
  role = aws_iam_role.task.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssmmessages:CreateControlChannel",
        "ssmmessages:CreateDataChannel",
        "ssmmessages:OpenControlChannel",
        "ssmmessages:OpenDataChannel",
      ]
      Resource = "*"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "ssm_secrets" {
  name = "${var.project_name}-${var.environment}-ssm-secrets"
  role = aws_iam_role.task_execution.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssm:GetParameters",
        "ssm:GetParameter",
      ]
      Resource = compact([
        var.db_url_parameter_arn,
        var.app_secret_parameter_arn,
        var.jwt_passphrase_parameter_arn,
        var.jwt_secret_key_parameter_arn,
        var.jwt_public_key_parameter_arn,
      ])
    }]
  })
}

# grant app task execution role access to Secrets Manager DATABASE_URL.
resource "aws_iam_role_policy" "app_secretsmanager" {
  count = var.db_url_secret_arn != "" ? 1 : 0
  name  = "${var.project_name}-${var.environment}-app-secretsmanager"
  role  = aws_iam_role.task_execution.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [var.db_url_secret_arn]
    }]
  })
}

# ── IAM: Migration Task Execution Role ───────────────────────────────────────
# Reads ADMIN_DATABASE_URL only — never DATABASE_URL or APP_SECRET.
# Attached to migration run-task calls; never to the ECS service.

resource "aws_iam_role" "migration_task_execution" {
  name               = "${var.project_name}-${var.environment}-migration-exec"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_iam_role_policy_attachment" "migration_execution" {
  role       = aws_iam_role.migration_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "migration_ssm" {
  name = "${var.project_name}-${var.environment}-migration-ssm"
  role = aws_iam_role.migration_task_execution.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssm:GetParameters",
        "ssm:GetParameter",
      ]
      Resource = [var.admin_db_url_parameter_arn]
    }]
  })
}

# grant migration/dbconsole/schema task execution role access to Secrets Manager ADMIN_DATABASE_URL.
resource "aws_iam_role_policy" "migration_secretsmanager" {
  count = var.admin_db_url_secret_arn != "" ? 1 : 0
  name  = "${var.project_name}-${var.environment}-migration-secretsmanager"
  role  = aws_iam_role.migration_task_execution.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [var.admin_db_url_secret_arn]
    }]
  })
}

# ── IAM: Bootstrap Task Execution Role ───────────────────────────────────────
# Reads MASTER_DATABASE_URL only — never DATABASE_URL, ADMIN_DATABASE_URL, or APP_SECRET.
# Attached to bootstrap run-task calls only; rotate or revoke master creds after initial setup.

resource "aws_iam_role" "bootstrap_task_execution" {
  name               = "${var.project_name}-${var.environment}-bootstrap-exec"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_iam_role_policy_attachment" "bootstrap_execution" {
  role       = aws_iam_role.bootstrap_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "bootstrap_ssm" {
  name = "${var.project_name}-${var.environment}-bootstrap-ssm"
  role = aws_iam_role.bootstrap_task_execution.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssm:GetParameters",
        "ssm:GetParameter",
      ]
      # Master DSN to connect; admin and app passwords to CREATE ROLE
      Resource = [
        var.master_db_url_parameter_arn,
        var.admin_db_password_parameter_arn,
        var.app_db_password_parameter_arn,
      ]
    }]
  })
}

# ── Migration Task Definition ─────────────────────────────────────────────────
# Same image as the app; command overridden to run Doctrine migrations.
# DATABASE_URL is populated from ADMIN_DATABASE_URL (DDL privileges).
# DB_ROLE_APP and DB_SCHEMA are plain env vars — not secrets.
# Network and SG are supplied at run-task time (ecs_migration_sg).

resource "aws_ecs_task_definition" "migrate" {
  family                   = "${var.project_name}-${var.environment}-migrate"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  execution_role_arn = aws_iam_role.migration_task_execution.arn
  # No task_role_arn — migration tasks do not need ECS Exec or AWS API calls

  container_definitions = jsonencode([{
    name      = "migrate"
    image     = var.image_uri
    essential = true

    command = ["php", "bin/console", "doctrine:migrations:migrate", "--no-interaction"]

    environment = [
      { name = "APP_ENV",     value = var.environment },
      { name = "DB_ROLE_APP", value = var.app_db_username },
      { name = "DB_SCHEMA",   value = var.db_schema },
    ]

    # DATABASE_URL is keyed to the admin user DSN — DDL privileges for migrations
    secrets = [
      { name = "DATABASE_URL", valueFrom = local.admin_db_url_valueFrom },
    ]

    readonlyRootFilesystem = true

    # /app/var is needed for Symfony cache warmup on first request
    linuxParameters = {
      tmpfs = [
        { containerPath = "/app/var", size = 256, mountOptions = ["noexec", "nosuid", "nodev"] },
        { containerPath = "/tmp",     size = 64,  mountOptions = ["noexec", "nosuid", "nodev"] },
      ]
    }

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = data.aws_region.current.name
        awslogs-stream-prefix = "migrate"
      }
    }
  }])

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── Bootstrap Task Definition ─────────────────────────────────────────────────
# Uses the official postgres image (psql available out of the box).
# Connects as master user to CREATE ROLE admin_xxx and app_xxx, and CREATE SCHEMA.
#
# The actual SQL command is passed as a run-task command override by the deploy
# workflow, which constructs the full psql invocation with -v variable bindings
# from the injected environment variables. The task definition provides the
# container config (image, secrets, non-sensitive env) only.
#
# Secrets injected at startup:
#   MASTER_DATABASE_URL  — connection string (master user, full privileges)
#   DB_ROLE_ADMIN_PASSWORD    — password for CREATE ROLE admin_xxx
#   DB_ROLE_APP_PASSWORD      — password for CREATE ROLE app_xxx
#
# Non-sensitive env vars (values known at plan time):
#   DB_ROLE_ADMIN    — role name to create/ensure (e.g. admin_production)
#   DB_ROLE_APP      — role name to create/ensure (e.g. app_production)
#   DB_SCHEMA            — schema to create/ensure (public for prod/staging; preview_N for PRs)

resource "aws_ecs_task_definition" "bootstrap" {
  family                   = "${var.project_name}-${var.environment}-bootstrap"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  execution_role_arn = aws_iam_role.bootstrap_task_execution.arn

  container_definitions = jsonencode([{
    name      = "bootstrap"
    image     = "public.ecr.aws/docker/library/postgres:18-alpine"
    essential = true

    # Placeholder — overridden by the deploy workflow with the full psql invocation.
    # The workflow reads infra/scripts/db-bootstrap.sql from the checked-out repo and
    # passes it via: psql "$MASTER_DATABASE_URL" -v ... -f /dev/stdin
    command = ["psql", "--version"]

    environment = [
      { name = "DB_ROLE_ADMIN", value = var.admin_db_username },
      { name = "DB_ROLE_APP",   value = var.app_db_username },
      { name = "DB_SCHEMA",     value = var.db_schema },
    ]

    secrets = [
      { name = "MASTER_DATABASE_URL",    valueFrom = var.master_db_url_parameter_arn },
      { name = "DB_ROLE_ADMIN_PASSWORD", valueFrom = var.admin_db_password_parameter_arn },
      { name = "DB_ROLE_APP_PASSWORD",   valueFrom = var.app_db_password_parameter_arn },
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options   = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = data.aws_region.current.name
        awslogs-stream-prefix = "bootstrap"
      }
    }
  }])

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── Schema Task Definition ────────────────────────────────────────────────────
# Used by per-PR preview deploys to create and drop preview_N schemas without
# master credentials. Connects as admin_preview via ADMIN_DATABASE_URL, which
# holds CREATE ON DATABASE privilege granted during the initial bootstrap.
# Command is overridden at run-task time (db-create-schema.sql or db-drop-schema.sql).
# Reuses migration_task_execution role — it already has access to ADMIN_DATABASE_URL.

resource "aws_ecs_task_definition" "schema" {
  family                   = "${var.project_name}-${var.environment}-schema"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  execution_role_arn = aws_iam_role.migration_task_execution.arn

  container_definitions = jsonencode([{
    name      = "schema"
    image     = "public.ecr.aws/docker/library/postgres:18-alpine"
    essential = true

    # Placeholder — overridden by the deploy/destroy workflow with the full psql invocation.
    command = ["psql", "--version"]

    environment = [
      { name = "DB_ROLE_ADMIN", value = var.admin_db_username },
      { name = "DB_ROLE_APP",   value = var.app_db_username },
    ]

    secrets = [
      { name = "ADMIN_DATABASE_URL", valueFrom = local.admin_db_url_valueFrom },
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = data.aws_region.current.name
        awslogs-stream-prefix = "schema"
      }
    }
  }])

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── Dbconsole Task Definition ─────────────────────────────────────────────────
# On-demand ephemeral task for ad-hoc database access via ECS Exec.
# Launch with --enable-execute-command, then shell in with aws ecs execute-command.
# Sessions are logged to CloudWatch (/ecs/<project>/<env>/exec).
# See docs/runbooks/rds-connectivity.md for the full connection procedure.
#
# Always connects as admin_<env> (ADMIN_DATABASE_URL) — never as master.

resource "aws_ecs_task_definition" "dbconsole" {
  family                   = "${var.project_name}-${var.environment}-dbconsole"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  execution_role_arn = aws_iam_role.migration_task_execution.arn
  task_role_arn      = aws_iam_role.task.arn  # ssmmessages:* — required for ECS Exec

  container_definitions = jsonencode([{
    name      = "dbconsole"
    image     = "public.ecr.aws/docker/library/postgres:18-alpine"
    essential = true
    command   = ["sleep", "infinity"]  # stays alive for the ECS Exec session

    secrets = [
      { name = "ADMIN_DATABASE_URL", valueFrom = local.admin_db_url_valueFrom },
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options   = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = data.aws_region.current.name
        awslogs-stream-prefix = "dbconsole"
      }
    }
  }])

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── Task Definition ───────────────────────────────────────────────────────────

resource "aws_ecs_task_definition" "app" {
  family                   = "${var.project_name}-${var.environment}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory

  # linux/arm64 (Graviton2) — cost-efficient Fargate
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  execution_role_arn = aws_iam_role.task_execution.arn
  task_role_arn      = aws_iam_role.task.arn

  container_definitions = jsonencode([{
    name      = "app"
    image     = var.image_uri
    essential = true

    portMappings = [{
      containerPort = 8080
      protocol      = "tcp"
    }]

    # Mirror the USER directive in the Dockerfile — defense-in-depth so the task
    # definition enforces non-root even if the image directive were ever removed.
    user = "1001:1001"

    # Container-level health check — independent of the ALB target group check.
    # Lets ECS mark the task unhealthy and replace it without waiting for ALB to deregister.
    # startPeriod covers Symfony cache warm-up on the first PHP request.
    healthCheck = {
      command     = ["CMD-SHELL", "wget -q -O /dev/null http://localhost:${PORT}/health || exit 1"]
      interval    = 30
      timeout     = 5
      retries     = 3
      startPeriod = 15
    }

    readonlyRootFilesystem = true

    # tmpfs mounts provide writable in-memory storage for paths that need writes.
    # noexec/nosuid/nodev harden each mount — PHP includes files via read(), not exec(),
    # so noexec does not affect Symfony cache or any PHP require/include.
    linuxParameters = {
      tmpfs = [
        { containerPath = "/app/var", size = 256, mountOptions = ["noexec", "nosuid", "nodev"] },
        { containerPath = "/config",  size = 32,  mountOptions = ["noexec", "nosuid", "nodev"] },
        { containerPath = "/data",    size = 32,  mountOptions = ["noexec", "nosuid", "nodev"] },
        { containerPath = "/tmp",     size = 64,  mountOptions = ["noexec", "nosuid", "nodev"] },
      ]
    }

    environment = [
      { name = "PORT", value = "8080" },
      # Use APP_ENV=prod (standard Symfony production env) so when@prod: config blocks apply.
      # var.environment (production/staging/preview-N) is used for ECS naming only.
      { name = "APP_ENV", value = "prod" },
      { name = "FRANKENPHP_WORKER_NUM", value = tostring(var.worker_num) },
      # Go GC soft limit: keeps the GC from being too passive and prevents OOM kills.
      # Computed as 90% of the Fargate task memory allocation so it scales automatically.
      { name = "GOMEMLIMIT", value = "${floor(var.memory * 0.9)}MiB" },
      # Base URL for Symfony's router in CLI/cron contexts (no HTTP request available).
      # Required for generating absolute URLs in emails, scheduled commands, etc.
      { name = "DEFAULT_URI", value = var.default_uri },
      # Shared directory path for cross-instance file sharing (e.g. uploaded assets).
      # Points to /app/var/share; mount an EFS volume here when multi-instance sharing is needed.
      { name = "APP_SHARE_DIR", value = "/app/var/share" },
      # CORS allowed origins regex — matched against the Origin request header.
      { name = "CORS_ALLOW_ORIGIN", value = var.cors_allow_origin },
    ]

    # Secrets pulled from SSM Parameter Store at task startup (never in task def JSON)
    secrets = [
      { name = "DATABASE_URL",   valueFrom = local.db_url_valueFrom },
      { name = "APP_SECRET",     valueFrom = var.app_secret_parameter_arn },
      { name = "JWT_PASSPHRASE", valueFrom = var.jwt_passphrase_parameter_arn },
      { name = "JWT_SECRET_KEY", valueFrom = var.jwt_secret_key_parameter_arn },
      { name = "JWT_PUBLIC_KEY", valueFrom = var.jwt_public_key_parameter_arn },
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options   = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = data.aws_region.current.name
        awslogs-stream-prefix = "app"
      }
    }
  }])

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

data "aws_region" "current" {}

# ── ALB Target Group ──────────────────────────────────────────────────────────

resource "aws_lb_target_group" "app" {
  name        = "${var.project_name}-${var.environment}-tg"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/health"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    matcher             = "200"
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── ECS Service ───────────────────────────────────────────────────────────────

resource "aws_ecs_service" "app" {
  name            = "${var.project_name}-${var.environment}"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = var.replica_count

  launch_type = var.use_spot ? null : "FARGATE"

  dynamic "capacity_provider_strategy" {
    for_each = var.use_spot ? [
      { provider = "FARGATE_SPOT", weight = 1, base = 0 },
      { provider = "FARGATE", weight = 0, base = 0 },
    ] : []

    content {
      capacity_provider = capacity_provider_strategy.value.provider
      weight            = capacity_provider_strategy.value.weight
      base              = capacity_provider_strategy.value.base
    }
  }

  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = true # No NAT Gateway — tasks need internet access for ECR/SSM
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "app"
    container_port   = 8080
  }

  # ECS Exec: allows `aws ecs execute-command --interactive --command /bin/sh`
  # to shell into running tasks for debugging, log inspection, and app console access.
  enable_execute_command = true

  # The deploy workflow controls when the service picks up a new task definition:
  #   1. terraform apply  — creates a new task definition revision
  #   2. bootstrap task   — creates/updates DB users and schema
  #   3. migrate task     — runs doctrine:migrations:migrate
  #   4. aws ecs update-service --task-definition <new-arn>  — rolls out the new image
  # Ignoring task_definition here prevents terraform from triggering a service deployment
  # before migrations have run. The workflow passes the new ARN explicitly in step 4.
  lifecycle {
    ignore_changes = [task_definition]
  }

  depends_on = [aws_iam_role_policy_attachment.ecs_execution]

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}
