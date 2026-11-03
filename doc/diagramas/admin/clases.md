## Diagrama de clases y componentes: creación de cuentas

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
        Tutor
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

    class CreateUserHandler {
        +create_user(AuthSession, AppState, NewUserRequest) Result
    }

    class AuthRepository {
        +has_role(String, UserRole) bool
    }

    class AdminRepository {
        +create_user(String, String, Bytes, UserRole, String) Result
    }

    NewUserRequest --> UserRole
    CreateUserHandler --> AppState
    CreateUserHandler --> NewUserRequest
    CreateUserHandler --> Backend
    CreateUserHandler --> AuthRepository
    CreateUserHandler --> AdminRepository
    Backend --> User
```

`NewUserRequest` es el DTO recibido por el endpoint administrativo. La foto
llega como Base64 y se convierte a bytes antes de entrar en el handler.
`CreateUserHandler` autentica la sesión, comprueba el rol y coordina el hash
de la contraseña y la persistencia.

Los repositorios se representan como componentes porque son módulos con
funciones, no clases. `AdminRepository` crea la cuenta y la fila asociada al
rol (`Alumno`, `Tutor`, `Administrador`, `Profesor` o `Familiar`).
