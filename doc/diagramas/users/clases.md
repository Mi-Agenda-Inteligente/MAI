## Diagrama de clases y componentes de usuarios

```mermaid
classDiagram
    direction LR

    class AppState {
        +pool
    }

    class NewUserRequest {
        +String username
        +String password
        +UserRole role
        +Option~String~ class
        +Option~Vec~u8~~ foto
    }

    class UserRole {
        <<enumeration>>
        Admin
        Alumno
        Profesor
        Familiar
    }

    class User {
        +String id
        +String username
        +String password_hash
    }

    class Backend {
        -pool
        +authenticate(Credentials) Option~User~
        +get_user(String) Option~User~
    }

    class UserHandlers {
        +create_user(...) Result
        +get_users(...) Result
        +get_user(...) Result
        +update_user(...) Result
        +change_password(...) Result
        +change_role(...) Result
    }

    class AuthRepository {
        +has_role(String, UserRole) bool
    }

    class UsersRepository {
        +create_user(String, String, Bytes, UserRole, String) Result
    }

    NewUserRequest --> UserRole
    UserHandlers --> AppState
    UserHandlers --> NewUserRequest
    UserHandlers --> Backend
    UserHandlers --> AuthRepository
    UserHandlers --> UsersRepository
    Backend --> User
```

`UserHandlers` contiene las operaciones HTTP de usuarios. Las operaciones
administrativas comprueban el rol mediante `db::auth`; el cambio de contraseña
usa Argon2 y el cambio de rol se ejecuta en una transacción.

Los repositorios se representan como componentes porque son módulos con
funciones, no clases. `UsersRepository` coordina `Usuario` y las tablas asociadas al rol
(`Alumno`, `Administrador`, `Profesor` o `Familiar`).
