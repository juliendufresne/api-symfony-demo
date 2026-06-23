# Feature: User

Read-only user resource. Two endpoints:

| Method | Route            | Description         |
| ------ | ---------------- | ------------------- |
| GET    | `/v1/users`      | Paginated list      |
| GET    | `/v1/users/{id}` | Single user by UUID |

Both follow identical layering. The diagrams below trace a single request
end-to-end through every file it touches.

---

## GET /v1/users/{id} — request flow

```mermaid
flowchart TD
    Client(["HTTP client"])
    Client -->|"GET /v1/users/{id}"| GUC

    subgraph Presentation["Presentation layer"]
        GUC["GetUserController
        src/User/Presentation/Controller/GetUserController.php"]
    end

    subgraph Shared["Shared infrastructure"]
        QB["QueryBus
        src/Shared/Infrastructure/Bus/QueryBus.php"]
    end

    subgraph Application["Application layer"]
        GUQ["GetUserQuery
        src/User/Application/Query/GetUser/GetUserQuery.php"]
        GUQH["GetUserQueryHandler
        src/User/Application/Query/GetUser/GetUserQueryHandler.php"]
        UR["UserResponse DTO
        src/User/Application/Query/UserResponse.php"]
    end

    subgraph Domain["Domain layer"]
        UID["UserId value object
        src/User/Domain/ValueObject/UserId.php"]
        REPO["UserRepositoryInterface
        src/User/Domain/Repository/UserRepositoryInterface.php"]
        USER["User entity
        src/User/Domain/Entity/User.php"]
    end

    subgraph Infrastructure["Infrastructure layer"]
        DUR["DoctrineUserRepository
        src/User/Infrastructure/Doctrine/DoctrineUserRepository.php"]
        ORM["UserOrmEntity
        src/User/Infrastructure/Doctrine/UserOrmEntity.php"]
        MAP["UserMapper
        src/User/Infrastructure/Doctrine/UserMapper.php"]
    end

    DB[("PostgreSQL
    table: users")]

    GUC -->|"new GetUserQuery(id)"| GUQ
    GUQ -->|"queryBus->ask()"| QB
    QB -->|"dispatch to query.bus"| GUQH
    GUQH -->|"new UserId(id)"| UID
    GUQH -->|"findById(UserId)"| REPO
    REPO -.->|"bound in services.yaml"| DUR
    DUR -->|"EntityManager::find()"| ORM
    ORM -->|"SELECT * FROM users WHERE id = ?"| DB
    DB -->|row| ORM
    ORM -->|"toDomain(orm)"| MAP
    MAP -->|"new User(...)"| USER
    USER -->|returned to handler| GUQH
    GUQH -->|"new UserResponse(...)"| UR
    UR -->|"json(response) → 200"| GUC
    GUC -->|"404 if null"| Client
    GUC -->|"200 + JSON body"| Client
```

### File-by-file responsibility

| File                          | Layer                    | Responsibility                                              |
| ----------------------------- | ------------------------ | ----------------------------------------------------------- |
| `GetUserController.php`       | Presentation             | Validates route param, dispatches query, maps null → 404    |
| `QueryBus.php`                | Shared infra             | Routes message to the `query.bus` Messenger bus             |
| `GetUserQuery.php`            | Application              | Immutable query object carrying the raw `id` string         |
| `GetUserQueryHandler.php`     | Application              | Orchestrates: builds `UserId`, calls repo, maps to DTO      |
| `UserId.php`                  | Domain                   | Value object wrapping the UUID string with equality         |
| `UserRepositoryInterface.php` | Domain (port)            | Contract: what the domain needs from persistence            |
| `User.php`                    | Domain                   | Domain entity — holds `UserId`, `email`, `createdAt`        |
| `DoctrineUserRepository.php`  | Infrastructure (adapter) | Implements port using Doctrine `EntityManager`              |
| `UserOrmEntity.php`           | Infrastructure           | Doctrine-annotated class mapped to the `users` table        |
| `UserMapper.php`              | Infrastructure           | Translates between `UserOrmEntity` and `User` domain entity |
| `UserResponse.php`            | Application              | Read model DTO serialized to JSON by the controller         |

---

## GET /v1/users — request flow

Same layering. The differences from the single-resource flow are highlighted.

```mermaid
flowchart TD
    Client(["HTTP client"])
    Client -->|"GET /v1/users?page=1&perPage=20"| LUC

    subgraph Presentation["Presentation layer"]
        LUC["ListUsersController
        src/User/Presentation/Controller/ListUsersController.php"]
    end

    subgraph Shared["Shared infrastructure"]
        QB["QueryBus
        src/Shared/Infrastructure/Bus/QueryBus.php"]
        PR["PaginatedResult
        src/Shared/Application/PaginatedResult.php"]
    end

    subgraph Application["Application layer"]
        LUQ["ListUsersQuery
        src/User/Application/Query/ListUsers/ListUsersQuery.php"]
        LUQH["ListUsersQueryHandler
        src/User/Application/Query/ListUsers/ListUsersQueryHandler.php"]
        UR["UserResponse DTO
        src/User/Application/Query/UserResponse.php"]
    end

    subgraph Domain["Domain layer"]
        REPO["UserRepositoryInterface
        src/User/Domain/Repository/UserRepositoryInterface.php"]
        USER["User entity
        src/User/Domain/Entity/User.php"]
    end

    subgraph Infrastructure["Infrastructure layer"]
        DUR["DoctrineUserRepository
        src/User/Infrastructure/Doctrine/DoctrineUserRepository.php"]
        ORM["UserOrmEntity
        src/User/Infrastructure/Doctrine/UserOrmEntity.php"]
        MAP["UserMapper
        src/User/Infrastructure/Doctrine/UserMapper.php"]
    end

    DB[("PostgreSQL
    table: users")]

    LUC -->|"clamp page + perPage"| LUC
    LUC -->|"new ListUsersQuery(page, perPage)"| LUQ
    LUQ -->|"queryBus->ask()"| QB
    QB -->|"dispatch to query.bus"| LUQH
    LUQH -->|"findPaginated(page, perPage)"| REPO
    LUQH -->|"count()"| REPO
    REPO -.->|"bound in services.yaml"| DUR
    DUR -->|"QueryBuilder LIMIT/OFFSET"| ORM
    ORM -->|"SELECT ... LIMIT ? OFFSET ?"| DB
    DB -->|rows| ORM
    ORM -->|"toDomain() per row"| MAP
    MAP -->|"User[]"| USER
    USER -->|returned to handler| LUQH
    LUQH -->|"array_map → UserResponse[]"| UR
    LUQH -->|"new PaginatedResult(items, total, page, perPage)"| PR
    PR -->|"hasMore() computed"| PR
    PR -->|"json(array envelope) → 200"| LUC
    LUC -->|"200 + paginated JSON body"| Client
```

### Response envelope

```json
{
  "items": [{ "id": "...", "email": "...", "createdAt": "..." }],
  "total": 2,
  "page": 1,
  "perPage": 20,
  "hasMore": false
}
```

`hasMore` is derived from `(page × perPage) < total` inside
`PaginatedResult::hasMore()`.

---

## Dependency rule

The arrows in the diagrams respect the hexagonal rule:

```
Presentation → Application → Domain ← Infrastructure
```

- Domain has **zero** imports from Application, Infrastructure, or Presentation.
- `UserRepositoryInterface` (domain port) points _inward_;
  `DoctrineUserRepository` (adapter) points _outward_ toward Doctrine — never
  the reverse.
- The DI binding (`services.yaml`) is the only place where the adapter is wired
  to the port. Swapping the persistence layer means changing one line there and
  writing a new adapter.
