## Logout
```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente
    participant Layer as Bearer/Auth layer
    participant Store as "tower_sessions SQLite store"
    participant Handler as POST /auth/logout

    Client->>Layer: Authorization: Bearer token
    alt Token válido
        activate Layer
        Layer->>Store: Carga la sesión
        activate Store
        Store-->>Layer: Sesión encontrada
        deactivate Store
        Layer->>Handler: AuthSession autenticada
        activate Handler
        Handler->>Handler: auth_session.logout()
        Handler->>Store: Elimina o invalida la sesión
        activate Store
        Store-->>Handler: Sesión eliminada
        deactivate Store
        Handler-->>Client: 204 No Content
        deactivate Handler
        deactivate Layer
        Client->>Layer: Reutiliza el token
        activate Layer
        Layer-->>Client: 401 Unauthorized
        deactivate Layer
    else Token ausente, inválido o caducado
        activate Layer
        Layer-->>Client: 401 Unauthorized
        deactivate Layer
    end
```
