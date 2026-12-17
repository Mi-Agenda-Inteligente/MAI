## Diagrama de clases y componentes de usuarios

```mermaid
---
config:
  layout: elk.force
---
classDiagram
    direction LR

    class AppState {
        +SqlitePool pool
        +EncryptionKey encryption_key
    }

    class NewUserRequest {
        +String username
        +String password
        +Option~UserRole~ role
        +Option~Vec~u8~~ foto
        +Option~OpcionesAccesibilidad~ opciones_accesibilidad
        +Option~OpcionesPersonalizacion~ opciones_personalizacion
    }

    class OpcionesAccesibilidad {
        +bool independencia
        +bool menos_estimulos
        +bool alumno_pictogramas
        +bool alumno_texto
        +bool contraste_alto
        +bool transiciones_lentas
    }

    class OpcionesPersonalizacion {
        +bool confeti
        +bool tamano_letra
        +Option~String~ tema
        +bool recordatorio
    }

    class GetUsersResponse {
        +String id
        +String username
        +UserRole role
        +Vec~String~ classes
    }

    class GetUsersQuery {
        +Option~String~ username
        +Option~UserRole~ role
    }

    class GetUserResponse {
        +String id
        +String username
        +UserRole role
        +Vec~String~ classes
        +Option~Vec~u8~~ foto
        +Option~OpcionesAccesibilidad~ opciones_accesibilidad
        +Option~OpcionesPersonalizacion~ opciones_personalizacion
    }

    class UpdateUserRequest {
        +Option~String~ username
        +Option~Vec~u8~~ foto
        +Option~OpcionesAccesibilidad~ opciones_accesibilidad
        +Option~OpcionesPersonalizacion~ opciones_personalizacion
    }

    class ChangePasswordRequest {
        +Option~String~ current_password
        +String new_password
    }

    class ChangeRoleRequest {
        +UserRole role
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

    class UserRecord {
        +String id
        +String username
        +UserRole role
        +Vec~String~ classes
    }

    class UserDetailRecord {
        +String id
        +String username
        +UserRole role
        +Option~Vec~u8~~ foto
        +Vec~String~ classes
        +Option~OpcionesAccesibilidad~ opciones_accesibilidad
        +Option~OpcionesPersonalizacion~ opciones_personalizacion
    }

    class NewUserWithOptions {
        +&str username
        +&str password_hash
        +Option~Vec~u8~~ encrypted_photo
        +UserRole role
        +Option~&str~ tutor_id
        +Option~OpcionesAccesibilidad~ opciones_accesibilidad
        +Option~OpcionesPersonalizacion~ opciones_personalizacion
    }

    class Backend {
        -pool
        +new(SqlitePool) Backend
        +authenticate(Credentials) Option~User~
        +get_user(String) Option~User~
    }

    class AuthAccess {
        <<module>>
        +has_role(&AppState, String, UserRole) Result~bool~
        +require_role(&AppState, String, UserRole) Result
        +require_admin(&AppState, String) Result
        +require_tutor(&AppState, String) Result
    }

    class AuthRepository {
        <<module>>
        +find_by_username(&SqlitePool, String) Result~Option~User~~
        +find_by_id(&SqlitePool, String) Result~Option~User~~
        +has_role(&SqlitePool, String, UserRole) Result~bool~
    }

    class UsersRepository {
        <<module>>
        +create_user_with_options(&SqlitePool, NewUserWithOptions) Result
        +get_users(&SqlitePool, Option~String~, Option~UserRole~) Result~Vec~UserRecord~~
        +get_user(&SqlitePool, String) Result~Option~UserDetailRecord~~
        +update_user_with_options(&SqlitePool, String, Option~String~, Option~&u8~, Option~OpcionesAccesibilidad~, Option~OpcionesPersonalizacion~, UserRole) Result
        +update_password(&SqlitePool, String, String) Result
        +update_role(&SqlitePool, String, UserRole) Result
        +delete_user(&SqlitePool, String) Result
    }

    class AlumRepository {
        <<module>>
        +get_students(&SqlitePool, String) Result~Vec~UserRecord~~
        +assign_student(&SqlitePool, String, String) Result
        +is_tutor_of(&SqlitePool, String, String) Result~bool~
    }

    class ClassesRepository {
        <<module>>
        +add_user_to_class(&SqlitePool, String, UserRole, i64) Result
        +remove_user_from_class(&SqlitePool, String, UserRole, i64) Result
        +add_user_to_classes(&SqlitePool, String, UserRole, &[i64]) Result
        +remove_user_from_all_classes(&SqlitePool, String, UserRole) Result
        +classes_for_user(&SqlitePool, String) Result~Vec~String~~
    }

    class AdminDbError {
        <<enumeration>>
        Database
        Classes
        UnknownRole
    }

    class UpdateRoleError {
        <<enumeration>>
        LastAdministrator
        UserNotFound
        Database
    }

    class DeleteUserError {
        <<enumeration>>
        LastAdministrator
        UserNotFound
        Database
    }

    class ClassDbError {
        <<enumeration>>
        NotFound
        MemberNotFound
        WrongMemberRole
        UnsupportedRole
        Database
    }

    class Crypto {
        <<module>>
        +encrypt(&[u8], &EncryptionKey) Result~Vec~u8~~
        +decrypt(&[u8], &EncryptionKey) Result~Vec~u8~~
    }

    NewUserRequest --> UserRole
    NewUserRequest --> OpcionesAccesibilidad
    NewUserRequest --> OpcionesPersonalizacion
    UpdateUserRequest --> OpcionesAccesibilidad
    UpdateUserRequest --> OpcionesPersonalizacion
    UpdateUserRequest ..> Option : deny_unknown_fields
    GetUserResponse --> UserRole
    GetUserResponse --> OpcionesAccesibilidad
    GetUserResponse --> OpcionesPersonalizacion
    GetUsersResponse --> UserRole
    GetUsersQuery --> UserRole
    ChangeRoleRequest --> UserRole
    User --> UserRole : role
    UserRecord --> UserRole
    UserDetailRecord --> UserRole
    UserDetailRecord --> OpcionesAccesibilidad
    UserDetailRecord --> OpcionesPersonalizacion
    NewUserWithOptions --> UserRole
    UserRole --> UserRole : Admin | Alumno | Profesor | Familiar
    Backend --> User
    Backend --> AuthRepository
    AuthAccess --> AuthRepository
    UsersRepository --> UserRole
    UsersRepository --> OpcionesAccesibilidad
    UsersRepository --> OpcionesPersonalizacion
    UsersRepository ..> AdminDbError
    UsersRepository ..> UpdateRoleError
    UsersRepository ..> DeleteUserError
    UsersRepository ..> ClassesRepository
    UsersRepository ..> Crypto
    AlumRepository ..> AdminDbError
    ClassesRepository ..> ClassDbError
    ClassesRepository ..> UserRole
    AlumRepository ..> ClassesRepository
```

Las operaciones HTTP de usuarios comprueban el rol mediante `db::auth` y
`auth::access`; el cambio de contraseña usa Argon2 y el cambio de rol se
ejecuta en una transacción. Las fotos se cifran con AES-256-GCM antes de
guardarlas y se descifran al consultar un usuario.

Los repositorios se representan como módulos con funciones, no clases.
`UsersRepository` coordina `Usuario` y las tablas asociadas al rol
(`Alumno`, `Administrador`, `Profesor` o `Familiar`). Las opciones de
accesibilidad y personalización solo se guardan para los alumnos. Las
clases siguen en `Clase`, `Clase_Tiene_Alumno` y `Clase_Tiene_Profesor` y se
consultan mediante `ClassesRepository`.

### DTOs actuales

- `NewUserRequest`: `username`, `password`, `role?` (por defecto `Alumno`),
  `foto?` en Base64, `opciones_accesibilidad?` y
  `opciones_personalizacion?`.
- `GetUsersResponse` y `GetUserResponse`: devuelven `classes: Vec<String>`
  (no un único campo `class`).
- `UpdateUserRequest`: solo `username?`, `foto?`,
  `opciones_accesibilidad?` y `opciones_personalizacion?`; no acepta clases
  y usa `deny_unknown_fields`.
- `ChangePasswordRequest`: `current_password?` y `new_password`.
- `ChangeRoleRequest`: `role: UserRole`.
- `AssignStudentRequest`: `student_id` y `tutor_id`.

### Permisos

- `POST /users`: administrador con cualquier rol; profesor solo `Alumno`,
  asignado automáticamente a su tutoría. Un username vacío o contraseña vacía
  devuelve `400`; username duplicado, `409`.
- `GET /users` y `DELETE /users/{id}`: solo administradores.
- `GET /users/{id}`: administrador, el propio usuario o tutor del alumno. Un
  usuario ajeno recibe `403`; uno inexistente `404`.
- `POST /users/{id}`: administrador, usuario no alumno sobre sí mismo, tutor
  sobre sus alumnos o alumno sobre sus propias opciones de personalización. Un
  alumno no puede modificar su username, foto ni opciones de accesibilidad.
  Username vacío devuelve `400`; duplicado, `409`.
- `POST /users/{id}/password`: administrador o el propio usuario. El no
  administrador debe enviar la contraseña actual correcta; si falta o falla,
  `400`. `new_password` vacía, `400`.
- `POST /users/{id}/role`: solo administradores. No se puede dejar el sistema
  sin administradores (`409`). El cambio elimina las asociaciones del rol
  anterior, crea únicamente la relación del nuevo rol sin clase y, si el nuevo
  rol es `Alumno`, crea opciones por defecto.
- `DELETE /users/{id}`: solo administradores. No se puede eliminar el último
  administrador (`409`). Al borrar se desasocian los Plan B de sus actividades
  y se eliminan tutorías, clases, opciones y actividades del alumno.
- `POST/DELETE /users/{id}/classes`, `POST/DELETE
  /users/{id}/classes/{class_id}`: solo administradores; el usuario debe ser
  `Alumno` o `Profesor` (`422` en otro caso). Clase o miembro inexistente,
  `404`; rol incorrecto o error de clase no soportado, `422`.

El nombre de usuario no puede quedar vacío ni duplicarse (409) y las fotos
viajan en Base64 en los DTOs HTTP.
