## Creación administrativa de una cuenta

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as "Bearer/Auth layer"
    participant Handler as "users::handlers::create_user"
    participant AuthRepo as "db::auth"
    participant Password as "auth::password"
    participant UsersRepo as "db::users"

    Client->>Layer: POST /users
    Note over Client,Layer: Authorization: Bearer token<br/>Body: NewUserRequest
    activate Client

    alt Token ausente, inválido o caducado
        activate Layer
        Layer-->>Client: 401 Unauthorized
        deactivate Layer
    else Token válido
        activate Layer
        Layer->>Handler: create_user(AuthSession, State<AppState>, Json<NewUserRequest>)
        activate Handler
        deactivate Layer
        Handler->>AuthRepo: has_role(&state.pool, &user.id, UserRole::Admin)
        activate AuthRepo
        AuthRepo-->>Handler: Result<bool>
        deactivate AuthRepo

        alt El usuario no es administrador
            Handler-->>Client: Err(StatusCode::FORBIDDEN)
        else Usuario administrador
            Handler->>Password: hash_password(&user_data.password)
            activate Password
            Password-->>Handler: Result<String>
            deactivate Password

            Handler->>UsersRepo: create_user(&state.pool, username, password_hash, foto, role, class)
            activate UsersRepo
            UsersRepo-->>Handler: Result<()>
            deactivate UsersRepo
            Handler-->>Client: Ok(()) / 200 OK
        end
        deactivate Handler
    end
    deactivate Client
```

La contraseña nunca se cifra: se almacena únicamente su hash Argon2. Los
detalles de persistencia quedan fuera de este diagrama.
