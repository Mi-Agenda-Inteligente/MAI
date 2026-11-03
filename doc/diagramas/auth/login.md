## Login

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as "Bearer auth layer"
    participant Handler as "auth::handlers::login"
    participant Session as AuthSession
    participant Backend as "auth::backend::Backend"
    participant Repo as "db::auth"
    participant Token as BearerTokenSession

    Client->>Layer: POST /auth/login (Credentials)
    activate Layer
    Layer->>Handler: Json<Credentials>
    deactivate Layer
    activate Handler
    Handler->>Session: authenticate(credentials)
    activate Session
    Session->>Backend: authenticate(credentials)
    activate Backend
    Backend->>Repo: find_by_username(username)
    Repo-->>Backend: Result<Option<User>>
    Backend->>Backend: verify_password(password, password_hash)
    alt Credenciales inválidas
        Backend-->>Session: None
        Session-->>Handler: None
        Handler-->>Client: 401 Unauthorized
    else Credenciales válidas
        Backend-->>Session: Some(User)
        deactivate Backend
        Session-->>Handler: User autenticado
        deactivate Session
        Handler->>Token: save()
        Token-->>Handler: token
        Handler-->>Client: 200 LoginResponse
    end
    deactivate Handler
```

La contraseña se valida contra su hash Argon2. El token Bearer representa la
sesión persistida por el stack de autenticación.
