## Diagrama de clases y componentes de autenticación
```mermaid
classDiagram
    direction LR

    class User {
        +String id
        +String username
        +String password_hash
    }

    class UserRole {
        <<enumeration>>
        Admin
        Alumno
        Profesor
        Familiar
    }

    class Credentials {
        +String username
        +String password
    }

    class LoginResponse {
        +String token
        +String tokenType
    }

    class MeResponse {
        +String id
        +String username
        +bool isAdmin
    }

    class Backend {
        -SqlitePool pool
        +authenticate(Credentials) Option~User~
        +get_user(String) Option~User~
    }

    class AuthDbModule {
        <<module>>
        +find_by_username(String) Result
        +find_by_id(String) Result
        +has_role(String, UserRole) bool
    }

    Backend --> User
    Backend --> AuthDbModule
    AuthDbModule --> UserRole
```

`User` y `UserRole` son tipos de la aplicación que representan datos
relacionados con la base de datos.
`Credentials`, `LoginResponse` y `MeResponse` son DTOs del contrato HTTP.
`LoginResponse.tokenType` y `MeResponse.isAdmin` son los nombres que tienen
esos campos en el JSON. `Backend` es el backend propio que adapta esos modelos
al sistema de autenticación. Las consultas del repositorio y los handlers son
módulos con funciones, no clases, por lo que no se representan como clases.

```text
POST /auth/login   → {username, password} → 200 {token, tokenType}
POST /auth/logout  → 204
GET  /auth/me      → 200 {id, username, isAdmin}
```

Las tablas de SQLite no son clases y se muestran separadamente:
`Usuario`, `Administrador`, `Profesor`, `Familiar`, `Alumno` y
`Tutoria`.
