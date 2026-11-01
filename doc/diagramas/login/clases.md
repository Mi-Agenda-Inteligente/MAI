## Diagrama de clases y componentes
```mermaid
classDiagram
    direction LR

    class User {
        +i64 id
        +String username
        +String password_hash
    }

    class UserRole {
        <<enumeration>>
        Admin
        Tutor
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
        +String token_type
    }

    class MeResponse {
        +i64 id
        +String username
        +bool is_admin
    }

    class Backend {
        -SqlitePool pool
        +authenticate(Credentials) Option~User~
        +get_user(i64) Option~User~
        +has_role(i64, UserRole) bool
    }

    Backend --> User
    Backend --> UserRole
```

`User` y `UserRole` son tipos de la aplicación que representan datos
relacionados con la base de datos.
`Credentials`, `LoginResponse` y `MeResponse` son DTOs del contrato HTTP.
`Backend` es el backend propio que adapta esos modelos al sistema de
autenticación. Las consultas del repositorio y los handlers son módulos con
funciones, no clases, por lo que no se representan como clases.

Las tablas de SQLite no son clases y se muestran separadamente:
