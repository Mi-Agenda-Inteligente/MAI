## Cambio de contraseña

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as "Bearer auth layer"
    participant Handler as "users::handlers::change_password"
    participant AuthRepo as "db::auth"
    participant Password as "auth::password"
    participant UsersRepo as "db::users"

    Client->>Layer: POST /users/{id}/password (ChangePasswordRequest)
    activate Client
    activate Layer
    alt Token ausente, inválido o caducado
        Layer-->>Client: 401 Unauthorized
    else Token válido
        Layer->>Handler: AuthSession + Path(id) + Json + State<AppState>
        deactivate Layer
        activate Handler
        Handler->>AuthRepo: find_by_id(&state.pool, &id)
        activate AuthRepo
        AuthRepo-->>Handler: Ok(Some(User)) / None
        deactivate AuthRepo
        alt Usuario no encontrado
            Handler-->>Client: 404 Not Found
        else Usuario encontrado
            Handler->>AuthRepo: has_role(&state.pool, &actor.id, Admin)
            activate AuthRepo
            AuthRepo-->>Handler: Ok(bool)
            deactivate AuthRepo
            alt Usuario ajeno y actor no administrador
                Handler-->>Client: 403 Forbidden
            else Usuario propio no administrador
                Handler->>Password: verify_password(current, password_hash)
				activate Password
                Password-->>Handler: true / false
				deactivate Password
                alt Contraseña actual ausente o incorrecta
                    Handler-->>Client: 400 Bad Request
                else Contraseña válida
                    Handler->>Password: hash_password(new_password)
					activate Password
                    Password-->>Handler: Ok(password_hash)
					deactivate Password
                    Handler->>UsersRepo: update_password(&state.pool, id, password_hash)
                    activate UsersRepo
                    UsersRepo-->>Handler: Ok(())
                    deactivate UsersRepo
                    Handler-->>Client: 204 No Content
                end
            else Administrador
                Handler->>Password: hash_password(new_password)
				activate Password
                Password-->>Handler: Ok(password_hash)
				deactivate Password
                Handler->>UsersRepo: update_password(&state.pool, id, password_hash)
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
