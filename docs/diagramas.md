# Diagramas de la API

Estos diagramas describen la implementación actual de la API: autenticación
con `axum-login`, sesiones persistidas por `tower-sessions` en SQLite, acceso
al esquema de `creacionTablas.sql` y documentación OpenAPI.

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
        +u64 expires_in
    }

    class MeResponse {
        +i64 id
        +String username
        +bool is_admin
    }

    class Backend {
        -SqlitePool pool
        +authenticate(Credentials) Option~User~
        +get_user(UserId) Option~User~
        +has_role(i64, UserRole) bool
    }

    class Repository {
        +find_by_username(SqlitePool, String) Option~User~
        +find_by_id(SqlitePool, i64) Option~User~
        +has_role(SqlitePool, i64, UserRole) bool
    }

    class AuthHandlers {
        +login(Credentials) LoginResponse
        +logout() StatusCode
        +me() MeResponse
    }

    class AuthSession {
        +Option~User~ user
        +login(User)
        +logout()
    }

    class BearerTokenSession {
        +save()
        +encode_token() String
    }

    AuthHandlers --> Credentials
    AuthHandlers --> LoginResponse
    AuthHandlers --> MeResponse
    AuthHandlers --> AuthSession
    AuthHandlers --> BearerTokenSession
    AuthSession --> Backend
    AuthSession --> User
    Backend --> Repository
    Backend --> User
    Backend --> UserRole
```

`User` y `UserRole` son tipos de la aplicación que representan datos
relacionados con la base de datos.
`Credentials`, `LoginResponse` y `MeResponse` son DTOs del contrato HTTP.
`AuthSession` y `BearerTokenSession` pertenecen al ecosistema de Axum y Tower.

Las tablas de SQLite no son clases y se muestran separadamente:

## Diagrama entidad-relación de la base de datos

```mermaid
erDiagram
    Usuario {
        INTEGER id PK
        BLOB foto
        TEXT Usuario UK
        TEXT Contrasena
    }

    Tutor {
        INTEGER idTutor PK, FK
        BLOB foto
        TEXT Usuario UK
        TEXT Contrasena
    }

    Administrador {
        INTEGER idTutor PK, FK
    }

    Profesor {
        INTEGER idTutor PK, FK
        TEXT idClase FK
    }

    Familiar {
        INTEGER idTutor PK, FK
    }

    Alumno {
        INTEGER idAlum PK, FK
        BLOB foto
        TEXT idClase FK
        TEXT Usuario UK
    }

    Clase {
        TEXT idClase PK
    }

    Actividad {
        INTEGER idActividad PK
        INTEGER idAlum FK
        TEXT Fecha
        TEXT HoraInicio
        TEXT HoraFinal
        TEXT Descripcion
        TEXT evaluacion
        BOOLEAN completa
    }

    Pictogramas_Disponibles {
        INTEGER idPict PK
        BLOB Imagen
        TEXT Descripcion
    }

    Tutoria {
        INTEGER idTutor PK, FK
        INTEGER idAlum PK, FK
    }

    Actividad_Tiene_Picto {
        INTEGER idPict PK, FK
        INTEGER idActividad PK, FK
        INTEGER Orden
    }

    Usuario ||--o| Alumno : "es"
    Usuario ||--o| Tutor : "es"
    Tutor ||--o| Administrador : "tiene rol"
    Tutor ||--o| Profesor : "tiene rol"
    Tutor ||--o| Familiar : "tiene rol"
    Clase ||--o{ Alumno : agrupa
    Clase ||--o{ Profesor : imparte
    Tutor ||--o{ Tutoria : realiza
    Alumno ||--o{ Tutoria : recibe
    Alumno ||--o{ Actividad : realiza
    Pictogramas_Disponibles ||--o{ Actividad_Tiene_Picto : incluye
    Actividad ||--o{ Actividad_Tiene_Picto : contiene
```

## Arranque de la aplicación

```mermaid
sequenceDiagram
    participant Main as main
    participant DB as db::connect
    participant SQLite as SQLite
    participant App as build_app
    participant Store as SqliteStore
    participant Router as Axum Router

    Main->>DB: connect()
    DB->>SQLite: Comprueba si existe Usuario
    alt Esquema inexistente
        DB->>SQLite: Ejecuta creacionTablas.sql
    end
    DB->>SQLite: Siembra admin y profesor
    DB-->>Main: SqlitePool
    Main->>App: build_app(pool)
    App->>Store: migrate()
    Store->>SQLite: Crea tower_sessions
    App->>Router: Registra auth, docs, health y CORS
    Router-->>Main: Aplicación HTTP
    Main->>Main: Escucha en 0.0.0.0:3000
```

## Login

```mermaid
sequenceDiagram
    participant Client as Cliente
    participant Handler as POST /auth/login
    participant Session as AuthSession
    participant Backend
    participant Repo as Repository
    participant DB as SQLite
    participant Bearer as BearerTokenSession
    participant Store as tower_sessions

    Client->>Handler: Credentials (username, password)
    Handler->>Session: authenticate(credentials)
    Session->>Backend: authenticate(credentials)
    Backend->>Repo: find_by_username(username)
    Repo->>DB: SELECT ... FROM Usuario
    DB-->>Repo: User
    Repo-->>Backend: User
    Backend->>Backend: verify_password(password, password_hash)
    Backend-->>Session: User o None
    alt Credenciales inválidas
        Session-->>Handler: None
        Handler-->>Client: 401 Unauthorized
    else Credenciales válidas
        Handler->>Session: login(user)
        Session->>Store: Guarda user_id y auth_hash
        Handler->>Bearer: save()
        Bearer->>Store: Persiste el registro de sesión
        Handler->>Bearer: encode_token()
        Bearer-->>Handler: Token opaco
        Handler-->>Client: 200 LoginResponse
    end
```

## Consulta del usuario autenticado y rol

```mermaid
sequenceDiagram
    participant Client as Cliente
    participant Layer as Bearer/Auth layer
    participant Store as tower_sessions
    participant Handler as GET /auth/me
    participant Backend
    participant Repo as Repository
    participant DB as SQLite

    Client->>Layer: Authorization: Bearer token
    Layer->>Store: Carga sesión por token
    Store-->>Layer: user_id y auth_hash
    Layer->>Backend: get_user(user_id)
    Backend->>Repo: find_by_id(user_id)
    Repo->>DB: SELECT ... FROM Usuario
    DB-->>Repo: User
    Repo-->>Backend: User
    Layer->>Handler: AuthSession con user
    Handler->>Backend: has_role(user_id, Admin)
    Backend->>Repo: has_role(...)
    Repo->>DB: SELECT EXISTS FROM Administrador
    DB-->>Repo: true o false
    Handler-->>Client: 200 MeResponse con isAdmin

    alt Token ausente, inválido o caducado
        Layer-->>Client: 401 Unauthorized
    end
```

## Logout

```mermaid
sequenceDiagram
    participant Client as Cliente
    participant Layer as Bearer/Auth layer
    participant Store as tower_sessions
    participant Handler as POST /auth/logout

    Client->>Layer: Authorization: Bearer token
    Layer->>Store: Carga la sesión
    Layer->>Handler: AuthSession autenticada
    Handler->>Handler: auth_session.logout()
    Handler->>Store: Elimina o invalida la sesión
    Handler-->>Client: 204 No Content
    Client->>Layer: Reutiliza el token
    Layer-->>Client: 401 Unauthorized
```

## Rutas y documentación

```mermaid
flowchart LR
    Client[Cliente HTTP] --> CORS[CorsLayer]
    CORS --> Router[Axum Router]
    Router --> Login["POST /auth/login"]
    Router --> Logout["POST /auth/logout"]
    Router --> Me["GET /auth/me"]
    Router --> Health["GET /health"]
    Router --> Docs["GET /docs"]
    Docs --> OpenAPI[OpenAPI + Scalar]
    Login --> AuthLayer[BearerTokenAuthManagerLayer]
    Logout --> AuthLayer
    Me --> AuthLayer
```
