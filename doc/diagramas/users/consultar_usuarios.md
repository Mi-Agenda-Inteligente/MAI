## Consulta de usuarios

El endpoint `GET /users` solo está disponible para administradores. El nombre
de usuario (`username`) y el rol (`role`) se envían como parámetros del
*query string*. Ambos son opcionales y se aplican conjuntamente cuando se
envían. `username` busca coincidencias parciales y `role` exige una
coincidencia exacta con `Admin`, `Alumno`, `Profesor` o `Familiar`.

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as "Bearer auth layer"
    participant Handler as "users::handlers::get_users"
    participant AuthRepo as "db::auth"
    participant UsersRepo as "db::users"

    Client->>Layer: GET /users?username&role
    activate Client
    activate Layer
    alt Token ausente, inválido o caducado
        Layer-->>Client: 401 Unauthorized
    else Token válido
        Layer->>Handler: AuthSession + State<AppState>
        deactivate Layer
        activate Handler
        Handler->>AuthRepo: has_role(&state.pool, &user.id, Admin)
        activate AuthRepo
        AuthRepo-->>Handler: Ok(true) / Ok(false)
        deactivate AuthRepo
        alt No es administrador
            Handler-->>Client: 403 Forbidden
        else Administrador
            Handler->>UsersRepo: get_users(&state.pool, username, role)
            activate UsersRepo
            UsersRepo-->>Handler: Ok(Vec<UserRecord>) filtrados
            deactivate UsersRepo
            Handler-->>Client: 200 Json<Vec<GetUsersResponse>>
        end
        deactivate Handler
    end
    deactivate Client
```
