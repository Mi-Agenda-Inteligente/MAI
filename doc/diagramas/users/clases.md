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
        +Option~OpcionesAccesibilidad~ opciones_accesibilidad
        +Option~OpcionesPersonalizacion~ opciones_personalizacion
    }

    class UpdateUserRequest {
        +Option~String~ username
        +Option~String~ class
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

    class ActivityRequest {
        +PlainDateTime fecha_inicio
        +PlainDateTime fecha_fin
        +Option~String~ descripcion
        +Vec~u32~ pictogramas
    }

    class ActivityDateQuery {
        +Option~PlainDateTime~ fechaInicio
        +Option~PlainDateTime~ fechaFin
    }

    class ActivityCompletionRequest {
        +bool completa
    }

    class ActivityResponse {
        +i64 id
        +PlainDateTime fecha_inicio
        +PlainDateTime fecha_fin
        +Option~String~ descripcion
        +bool completa
        +Vec~u32~ pictogramas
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
        <<module>>
        +find_by_username(String) Result
        +find_by_id(String) Result
        +has_role(String, UserRole) bool
    }

    class UsersRepository {
        <<module>>
        +create_user_with_options(...) Result
        +get_users(Option~String~, Option~UserRole~) Result
        +get_user(String) Result
        +update_user_with_options(...) Result
        +update_password(String, String) Result
        +update_role(String, UserRole) Result
    }

    class AlumRepository {
        <<module>>
        +get_students(String) Result
        +assign_student(String, String) Result
        +is_tutor_of(String, String) bool
        +has_independence(String) bool
        +get_accessibility_options(String) Result
        +set_accessibility_options(String, OpcionesAccesibilidad) Result
    }

    class ActivityRepository {
        <<module>>
        +list(String, Option~PlainDateTime~, Option~PlainDateTime~) Result
        +create(String, ActivityRequest) Result
        +get(String, i64) Result
        +update(String, i64, ActivityRequest) Result
        +set_completion(String, i64, bool) Result
        +delete(String, i64) Result
    }

    class Crypto {
        <<module>>
        +encrypt(Vec~u8~, EncryptionKey) Result
        +decrypt(Vec~u8~, EncryptionKey) Result
    }

    NewUserRequest --> UserRole
    NewUserRequest --> OpcionesAccesibilidad
    NewUserRequest --> OpcionesPersonalizacion
    UpdateUserRequest --> OpcionesAccesibilidad
    UpdateUserRequest --> OpcionesPersonalizacion
    GetUserResponse --> UserRole
    GetUserResponse --> OpcionesAccesibilidad
    GetUserResponse --> OpcionesPersonalizacion
    GetUsersResponse --> UserRole
    GetUsersQuery --> UserRole
    ChangeRoleRequest --> UserRole
    Backend --> User
    Backend --> AuthRepository
    UsersRepository --> OpcionesAccesibilidad
    UsersRepository --> OpcionesPersonalizacion
    AlumRepository --> OpcionesAccesibilidad
    UsersRepository ..> Crypto

```

Las operaciones HTTP de usuarios comprueban el rol mediante `db::auth`; el
cambio de contraseña usa Argon2 y el cambio de rol se ejecuta en una
transacción. Las fotos se cifran con AES-256-GCM antes de guardarlas y se
descifran al consultar un usuario.

Los repositorios se representan como módulos con funciones, no clases.
`UsersRepository` coordina `Usuario` y las tablas asociadas al rol
(`Alumno`, `Administrador`, `Profesor` o `Familiar`). Las opciones de
accesibilidad y personalización solo se guardan para los alumnos.

### Permisos de actualización

`POST /users/{id}` permite:

- A un administrador, editar cualquier usuario.
- A un usuario no alumno, editar su propio perfil.
- A un tutor, editar los alumnos que tiene tutorizados.
- A un alumno, editar únicamente sus propias opciones de personalización. No
  puede modificar su usuario, clase, foto ni opciones de accesibilidad.

El nombre de usuario no puede quedar vacío ni duplicarse (409) y las fotos
viajan en Base64 en los DTOs HTTP.
