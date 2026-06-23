# 304 — Infrastructure Migration: Public to Private Subnets

## Overview

The default infrastructure uses **ECS Fargate tasks in public subnets** with
security groups enforcing all access control (see ADR-003). This is secure for
most projects.

Migrate to **private subnets + NAT Gateway** when:

- A compliance framework (PCI-DSS, SOC 2, HIPAA, ISO 27001) explicitly requires
  that application instances have no public IP
- Your organisation's security policy mandates private subnets for all compute
- A security audit flags public-IP compute as a finding — even when security
  groups are correctly configured

**Do not migrate** solely because private subnets feel more secure. The current
posture — no inbound traffic to ECS tasks except from the ALB security group,
RDS already in a private subnet — is a sound security architecture.

---

## Cost Impact

| Component added                            | Monthly cost                  |
| ------------------------------------------ | ----------------------------- |
| NAT Gateway (1 per AZ, typically 2)        | ~$32–64                       |
| Remove: public IP assignment for ECS tasks | -$0 (already free on Fargate) |
| **Net addition**                           | **~$32–64/month**             |

A single NAT Gateway (one AZ, accepting some HA trade-off) costs ~$32/month. Two
NAT Gateways (one per AZ, full HA) cost ~$64/month. Choose based on your
availability requirements.

Total monthly cost after migration: **~$78–110/month**.

---

## What Changes

| Component         | Before (public subnets)                     | After (private subnets)      |
| ----------------- | ------------------------------------------- | ---------------------------- |
| ECS Fargate tasks | Public subnet, public IP, no inbound via SG | Private subnet, no public IP |
| ALB               | Public subnet                               | Public subnet (unchanged)    |
| RDS               | Private subnet                              | Private subnet (unchanged)   |
| Bastion           | Public subnet                               | Public subnet (unchanged)    |
| NAT Gateway       | Not present                                 | Public subnet, one per AZ    |
| ECS task outbound | Direct via public IP                        | Via NAT Gateway              |

---

## Terraform Changes

All changes are isolated to the networking and ECS modules. Application code,
Docker images, and CI/CD pipelines are unchanged.

### 1. Add NAT Gateway(s)

```hcl
# In infra/modules/networking/main.tf

resource "aws_eip" "nat" {
  count  = var.nat_gateway_count  # 1 for single-AZ, 2 for multi-AZ
  domain = "vpc"
}

resource "aws_nat_gateway" "main" {
  count         = var.nat_gateway_count
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  depends_on = [aws_internet_gateway.main]
}
```

### 2. Add private route tables pointing to NAT Gateway

```hcl
resource "aws_route_table" "private" {
  count  = var.nat_gateway_count
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main[count.index].id
  }
}

resource "aws_route_table_association" "private" {
  count          = length(aws_subnet.private)
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index % var.nat_gateway_count].id
}
```

### 3. Move ECS tasks to private subnets

```hcl
# In infra/modules/ecs/main.tf
# Change subnet_ids and assign_public_ip

resource "aws_ecs_service" "app" {
  # ...
  network_configuration {
    subnets          = var.private_subnet_ids   # was: var.public_subnet_ids
    security_groups  = [aws_security_group.ecs_tasks.id]
    assign_public_ip = false                    # was: true
  }
}
```

### 4. Update module variables

```hcl
# In infra/modules/networking/variables.tf
variable "nat_gateway_count" {
  description = "Number of NAT Gateways. 1 = single-AZ (cheaper). 2 = multi-AZ (recommended for production)."
  type        = number
  default     = 1
}
```

```hcl
# In infra/environments/production/main.tf
module "ecs" {
  source             = "../../modules/ecs"
  private_subnet_ids = module.networking.private_subnet_ids  # add this
  public_subnet_ids  = module.networking.public_subnet_ids   # keep for ALB
}
```

### 5. No changes required in

- ALB configuration (already in public subnets)
- RDS configuration (already in private subnet)
- Bastion configuration (already in public subnet)
- Security group rules (ECS task SG already only accepts from ALB SG)
- GitHub Actions workflows
- Application code
- Docker images
- Cloudflare DNS records

---

## Migration Procedure (zero-downtime)

> Run `terraform plan` at each step and review before applying.

### Step 1 — Provision NAT Gateway(s) without moving tasks

Apply only the NAT Gateway resources. ECS tasks remain in public subnets. Verify
the NAT Gateway is active in the AWS console.

```bash
terraform apply -target=aws_eip.nat -target=aws_nat_gateway.main -target=aws_route_table.private -target=aws_route_table_association.private
```

### Step 2 — Test outbound connectivity through NAT Gateway (optional but recommended)

Launch a temporary EC2 instance in a private subnet, verify it can reach the
internet via the NAT Gateway. Terminate the instance.

### Step 3 — Update ECS service subnet configuration

Change `subnet_ids` to private subnets and `assign_public_ip` to `false` in your
Terraform ECS module. Apply.

```bash
terraform apply -target=module.ecs
```

ECS performs a rolling deployment: new tasks launch in private subnets, old
tasks in public subnets are drained and terminated. Downtime: none (ALB routes
to healthy tasks throughout).

### Step 4 — Verify

- [ ] ALB health checks pass for all tasks
- [ ] Application responds correctly through the ALB
- [ ] RDS connectivity from ECS tasks is unaffected
- [ ] CloudWatch Logs receiving task logs (confirms outbound via NAT Gateway is
      working)
- [ ] No tasks with public IPs visible in ECS console

### Step 5 — Confirm and clean up

Once verified stable (recommend 30 minutes minimum), the migration is complete.
The public subnet route table (pointing to the Internet Gateway) remains — it is
still used by the ALB and bastion.

---

## Rollback

If issues arise at Step 3, revert `subnet_ids` and `assign_public_ip` to public
subnet values and re-apply. ECS rolls tasks back to public subnets. NAT Gateway
resources can remain and be destroyed separately with no traffic impact.

```bash
# Revert terraform changes, then:
terraform apply -target=module.ecs

# Once stable, optionally destroy NAT resources:
terraform destroy -target=aws_nat_gateway.main -target=aws_eip.nat -target=aws_route_table.private -target=aws_route_table_association.private
```

---

## Post-Migration Notes

- **Egress cost:** NAT Gateway charges $0.045/GB for data processed. For a
  low-traffic API, this is negligible. Monitor via AWS Cost Explorer if traffic
  grows significantly.
- **VPC Endpoints (optional cost optimisation):** If ECR image pulls and
  CloudWatch Logs egress are generating meaningful NAT Gateway data charges, add
  VPC Interface Endpoints for `ecr.api`, `ecr.dkr`, `logs`, and an S3 Gateway
  Endpoint. Each Interface Endpoint costs ~$7/month but can reduce NAT Gateway
  data charges for high-pull-frequency workloads.
- **HA recommendation:** For production with strict availability requirements,
  use 2 NAT Gateways (one per AZ). A single NAT Gateway is a single point of
  failure for outbound traffic from private subnets.
