## Creación de una cuenta

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as "Bearer/Auth layer"
    participant Handler as "admin::handlers::create_user"
    participant State as AppState
    participant AuthRepo as "db::auth"
    participant Password as "auth::password"
    participant Crypto as "crypto"
    participant AdminRepo as "db::admin"
    participant DB as SQLite

    Client->>Layer: GET /admin/create_user
    Note over Client,Layer: Authorization: Bearer token<br/>Body: NewUserRequest

    alt Token ausente, inválido o caducado
        Layer-->>Client: 401 Unauthorized
    else Token válido
        Layer->>Handler: AuthSession + Json<NewUserRequest>
        Handler->>State: Extrae pool y encryption_key
        Handler->>AuthRepo: has_role(pool, user.id, Admin)
        AuthRepo->>DB: SELECT EXISTS en Administrador
        DB-->>AuthRepo: true/false

        alt El usuario no es administrador
            AuthRepo-->>Handler: false
            Handler-->>Client: 403 Forbidden
        else Usuario administrador
            AuthRepo-->>Handler: true
            Handler->>Password: hash_password(password)
            Password-->>Handler: password_hash

            opt Hay foto
                Handler->>Crypto: encrypt(foto, encryption_key)
                Crypto-->>Handler: bytes cifrados con nonce
            end

            Handler->>AdminRepo: create_user(pool, datos, role, class)
            AdminRepo->>DB: BEGIN
            AdminRepo->>DB: INSERT Usuario
            AdminRepo->>DB: INSERT tabla del rol
            AdminRepo->>DB: COMMIT
            DB-->>AdminRepo: Cuenta creada
            AdminRepo-->>Handler: Ok(())
            Handler-->>Client: 200 OK
        end
    end
```

La creación se ejecuta en una transacción para evitar que exista un usuario
sin su relación de rol. La contraseña nunca se cifra: se almacena únicamente
su hash Argon2. La foto, cuando está presente, se cifra con AES-GCM antes de
ser entregada al repositorio.
