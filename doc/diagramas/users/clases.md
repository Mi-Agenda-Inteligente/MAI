## Diagrama de clases y componentes de usuarios

```mermaid
classDiagram
    direction TB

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

    class GetUsersResponse {
        +String id
        +String username
        +UserRole role
        +Option~String~ class
    }

    class GetUsersQuery {
        +Option~String~ username
        +Option~UserRole~ role
    }

    class GetUserResponse {
        +String id
        +String username
        +UserRole role
        +Option~String~ class
        +Option~Vec~u8~~ foto
    }

    class UpdateUserRequest {
        +Option~String~ username
        +Option~String~ class
        +Option~Vec~u8~~ foto
    }

    class ChangePasswordRequest {
        +Option~String~ current_password
        +String new_password
    }

    class ChangeRoleRequest {
        +UserRole role
    }

    class ActivityRequest {
        +String fecha
        +String hora_inicio
        +String hora_final
        +Option~String~ descripcion
        +Option~bool~ completa
    }

    class ActivityResponse {
        +i64 id
        +String fecha
        +String hora_inicio
        +String hora_final
        +Option~String~ descripcion
        +bool completa
    }

    class AssignStudentRequest {
        +String student_id
        +String tutor_id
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

    class AuthRepository {
        +has_role(String, UserRole) bool
    }

    class UsersRepository {
        +create_user(...) Result
        +get_users(...) Result
        +get_user(...) Result
        +update_user(...) Result
        +update_password(...) Result
        +update_role(...) Result
    }

    class AlumRepository {
        +get_students(String) Result
        +assign_student(String, String) Result
        +is_tutor_of(String, String) bool
    }

    class ActivityRepository {
        +list(String) Result
        +create(String, ActivityRequest) Result
        +get(String, i64) Result
        +update(String, i64, ActivityRequest) Result
    }

    NewUserRequest --> UserRole
    GetUsersQuery --> UserRole
    ChangeRoleRequest --> UserRole
    Backend --> User
```

Las operaciones HTTP de usuarios comprueban el rol mediante `db::auth`; el
cambio de contraseña usa Argon2 y el cambio de rol se ejecuta en una
transacción.

Los repositorios se representan como componentes porque son módulos con
funciones, no clases. `UsersRepository` coordina `Usuario` y las tablas asociadas al rol
(`Alumno`, `Administrador`, `Profesor` o `Familiar`).
