## Creación de cuentas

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
        Handler->>AuthRepo: Comprueba roles Admin y Profesor
        activate AuthRepo
        AuthRepo-->>Handler: (is_admin, is_professor)
        deactivate AuthRepo

        alt No es administrador ni profesor, o profesor con rol distinto de Alumno
            Handler-->>Client: Err(StatusCode::FORBIDDEN)
        else Administrador o profesor creando un alumno
            Handler->>Password: hash_password(&user_data.password)
            activate Password
            Password-->>Handler: Result<String>
            deactivate Password

            Handler->>UsersRepo: create_user(..., class, tutor_id)
            Note right of UsersRepo: tutor_id solo se proporciona para profesores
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
detalles de persistencia quedan fuera de este diagrama. Los administradores
pueden crear usuarios con cualquier rol. Los profesores solo pueden crear
alumnos, que quedan asignados automáticamente a su tutoría.
Si se omite `role` en la solicitud, se crea un alumno.
