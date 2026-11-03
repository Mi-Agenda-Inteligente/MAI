## Consulta de un usuario

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as "Bearer auth layer"
    participant Handler as "users::handlers::get_user"
    participant AuthRepo as "db::auth"
    participant UsersRepo as "db::users"
    participant Crypto as "crypto::decrypt"

    Client->>Layer: GET /users/{id}
    activate Client
    activate Layer
    alt Token ausente, inválido o caducado
        Layer-->>Client: 401 Unauthorized
    else Token válido
        Layer->>Handler: AuthSession + Path(id) + State<AppState>
        deactivate Layer
        activate Handler
        Handler->>AuthRepo: has_role(&state.pool, &user.id, Admin)
        activate AuthRepo
        AuthRepo-->>Handler: Ok(bool)
        deactivate AuthRepo
        alt Usuario ajeno y actor no administrador
            Handler-->>Client: 403 Forbidden
        else Acceso permitido
            Handler->>UsersRepo: get_user(&state.pool, &id)
            activate UsersRepo
            UsersRepo-->>Handler: Ok(Some(UserDetailRecord)) / None
            deactivate UsersRepo
            alt Usuario no encontrado
                Handler-->>Client: 404 Not Found
            else Usuario encontrado
                Handler->>Crypto: decrypt(foto, &state.encryption_key)
                activate Crypto
                Crypto-->>Handler: Ok(Option<Vec<u8>>)
                deactivate Crypto
                Handler-->>Client: 200 Json<GetUserResponse>
            end
        end
        deactivate Handler
    end
    deactivate Client
```
