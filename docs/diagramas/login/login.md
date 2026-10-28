## Login
```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Handler as "handlers::login"
    participant Session as AuthSession
    participant Backend
    participant Repo as Repository
    participant DB as SQLite
    participant Bearer as BearerTokenSession
    Client->>Handler: POST /auth/login (credentials)
    activate Client
    
    activate Handler
    Handler->>Session: authenticate(credentials)
    activate Session
    Session->>Backend: authenticate(credentials)
    activate Backend
    Backend->>Repo: find_by_username(username)
    activate Repo
    Repo->>DB: SELECT ... FROM Usuario
    activate DB
    DB-->>Repo: User
    deactivate DB
    deactivate Repo
    Repo-->>Backend: User
    Backend->>Backend: verify_password(password, password_hash)
    alt Credenciales inválidas
        Backend-->>Session: None
        Session-->>Handler: None
        Handler-->>Client: 401 Unauthorized
    else Credenciales válidas
        Backend-->>Session: User
        deactivate Backend
        Handler->>Session: login(user)
        activate Store
        Session-->>Handler: Sesión iniciada
        deactivate Session
        Handler->>Bearer: save()
        activate Bearer
        Bearer-->>Handler: Sesión guardada
        deactivate Bearer
        Handler->>Bearer: encode_token()
        activate Bearer
        Bearer-->>Handler: Token opaco
        deactivate Bearer
        Handler-->>Client: 200 LoginResponse
    end
    deactivate Handler
    deactivate Client
```
