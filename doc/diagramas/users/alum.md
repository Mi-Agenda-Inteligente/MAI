## Gestión de alumnos tutorizados

`GET /alum` y `POST /alum` requieren una sesión cuyo usuario exista en
`Tutor`. El `POST` recibe `student_id` y `tutor_id` en el cuerpo JSON. Un
administrador puede asignar el alumno a cualquier tutor. Por ahora, los
tutores no administradores no pueden realizar asignaciones. Repetir la
asignación no genera una relación duplicada.

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Handler as "alum::handlers"
    participant DB as "db::alum"

    Client->>Handler: GET /alum
    Handler->>DB: get_students(tutor_id)
    DB-->>Handler: Vec<GetUsersResponse>
    Handler-->>Client: 200 OK

    Client->>Handler: POST /alum {student_id}
    Handler->>DB: assign_student(tutor_id, student_id)
    DB-->>Handler: Ok(())
    Handler-->>Client: 204 No Content
```

Un tutor también puede consultar `GET /users/{id}` cuando existe una fila
correspondiente en `Tutoria` para ese alumno.

Las actividades se gestionan con estas rutas:

- `GET /alum/{id}/act`: lista las actividades del alumno.
- `POST /alum/{id}/act`: crea una actividad para el alumno.
- `GET /alum/{id}/act/{idAct}`: obtiene el detalle de una actividad.
- `POST /alum/{id}/act/{idAct}`: modifica una actividad existente.
- `DELETE /alum/{id}/act/{idAct}`: elimina la actividad del alumno.

Estas rutas solo son accesibles por el propio alumno o por sus tutores.
