# Symfony API

Symfony 8 REST API running on FrankenPHP, backed by PostgreSQL, deployed to AWS
ECS.

## Prerequisites

| Tool           | Version |
| -------------- | ------- |
| Git            | 2.x+    |
| Docker Engine  | 24+     |
| Docker Compose | v2+     |
| Make           | any     |
| mkcert         | 1.x+    |

## Quick start

```bash
git clone <repo-url>
cd <project>
make install
make up
```

The application is available at `https://app.localhost` once `make up`
completes. See [docs/101-dev-setup.md](docs/101-dev-setup.md) for the full
setup guide, IDE configuration, and first-commit walkthrough.

## Essential commands

| Command            | Description                                     |
| ------------------ | ----------------------------------------------- |
| `make up`          | Start the development environment               |
| `make lint`        | Run all linters (shell, PHP, Prettier, PHPStan) |
| `make fix`         | Auto-fix formatting and code style              |
| `make test`        | Run the full test suite                         |
| `make coverage`    | Run tests with the coverage gate                |
| `make db-fixtures` | Purge and reload development fixtures           |

Full reference: [docs/102-commands.md](docs/102-commands.md)

## Documentation

| Document                                                           | Purpose                             |
| ------------------------------------------------------------------ | ----------------------------------- |
| [docs/101-dev-setup.md](docs/101-dev-setup.md)                     | Setup guide — clone to first commit |
| [docs/102-commands.md](docs/102-commands.md)                       | All `make` targets                  |
| [docs/201-api.md](docs/201-api.md)                                 | API design standards                |
| [docs/202-database-migrations.md](docs/202-database-migrations.md) | Migration conventions               |
| [docs/adr/](docs/adr/)                                             | Architecture Decision Records       |
| [docs/runbooks/](docs/runbooks/)                                   | Operations runbooks                 |
| [.github/CONTRIBUTING.md](.github/CONTRIBUTING.md)                 | Branching, commits, PR process      |

## Tech stack

| Layer     | Technology         |
| --------- | ------------------ |
| Language  | PHP 8.5            |
| Framework | Symfony 8          |
| Runtime   | FrankenPHP (Caddy) |
| Database  | PostgreSQL         |
| Hosting   | AWS ECS (Fargate)  |
