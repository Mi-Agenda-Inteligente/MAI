## Cambio de rol

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as "Bearer auth layer"
    participant Handler as "users::handlers::change_role"
    participant AuthRepo as "db::auth"
    participant UsersRepo as "db::users"

    Client->>Layer: POST /users/{id}/role (ChangeRoleRequest)
    activate Client
    activate Layer
    alt Token ausente, inválido o caducado
        Layer-->>Client: 401 Unauthorized
    else Token válido
        Layer->>Handler: AuthSession + Path(id) + Json + State<AppState>
        deactivate Layer
        activate Handler
        Handler->>AuthRepo: has_role(&state.pool, &actor.id, Admin)
        activate AuthRepo
        AuthRepo-->>Handler: Ok(true) / Ok(false)
        deactivate AuthRepo
        alt Actor no administrador
            Handler-->>Client: 403 Forbidden
        else Administrador
            Handler->>UsersRepo: update_role(&state.pool, id, role)
            activate UsersRepo
            UsersRepo->>UsersRepo: Inicia transacción
            UsersRepo->>UsersRepo: Comprueba usuario y administradores restantes
            alt Usuario no encontrado
                UsersRepo-->>Handler: Err(UserNotFound)
                Handler-->>Client: 404 Not Found
            else Último administrador
                UsersRepo-->>Handler: Err(LastAdministrator)
                Handler-->>Client: 409 Conflict
            else Cambio válido
                UsersRepo->>UsersRepo: Elimina las relaciones de clase del rol anterior
                UsersRepo->>UsersRepo: Crea el nuevo rol sin asignar ninguna clase
                UsersRepo-->>Handler: Ok(())
                Handler-->>Client: 204 No Content
            end
            deactivate UsersRepo
        end
        deactivate Handler
    end
    deactivate Client
```
