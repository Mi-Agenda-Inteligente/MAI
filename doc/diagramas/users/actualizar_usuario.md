## Actualización de datos de usuario

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as "Bearer auth layer"
    participant Handler as "users::handlers::update_user"
    participant UsersRepo as "db::users"
    participant Crypto as "crypto::encrypt"

    Client->>Layer: POST /users/{id} (UpdateUserRequest)
    activate Client
    activate Layer
    alt Token ausente, inválido o caducado
        Layer-->>Client: 401 Unauthorized
    else Token válido
        Layer->>Handler: AuthSession + Path(id) + Json + State<AppState>
        deactivate Layer
        activate Handler
        Handler->>UsersRepo: get_user(&state.pool, &id)
        activate UsersRepo
        UsersRepo-->>Handler: Ok(Some(UserDetailRecord)) / None
        deactivate UsersRepo
        alt Usuario no encontrado
            Handler-->>Client: 404 Not Found
        else Usuario encontrado
            Handler->>Handler: Comprueba actor, rol y permisos
            alt Sin permiso
                Handler-->>Client: 403 Forbidden
            else Permitido
                opt Foto incluida
                    Handler->>Crypto: encrypt(foto, &state.encryption_key)
                    activate Crypto
                    Crypto-->>Handler: Ok(encrypted_photo)
                    deactivate Crypto
                end
                Handler->>UsersRepo: update_user(&state.pool, id, username, photo, class, role)
                activate UsersRepo
                UsersRepo-->>Handler: Ok(())
                deactivate UsersRepo
                Handler-->>Client: 204 No Content
            end
        end
        deactivate Handler
    end
    deactivate Client
```
