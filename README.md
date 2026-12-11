# MAI
Proyecto de prácticas de DGP y MDA

## Documentación de la API

**La documentación de la api se puede encontrar aquí (el enlace cambiará cada vez que cambie la api):** https://registry.scalar.com/share/apis/dcgWJhLLzHDames2lJJKS

Para iniciar la API, ejecuta desde la raíz del proyecto:

```bash
cargo run --manifest-path api/Cargo.toml
```

Cuando el servidor esté ejecutándose, abre en el navegador:

<http://localhost:3000/docs>

Esta ruta muestra la documentación interactiva de la API generada a partir del
esquema OpenAPI. El documento en JSON está disponible en
<http://localhost:3000/docs/openapi.json>.

Para guardar el documento en un archivo con el servidor arrancado:

```bash
curl http://localhost:3000/docs/openapi.json -o doc/api.json
```

### Configuración del servidor

`ENCRYPTION_KEY` es obligatoria y debe contener 64 caracteres hexadecimales
(32 bytes para AES-256-GCM). En modo debug, si falta, el servidor puede
generarla usando `aes-gcm` y guardarla en `.env`; después preguntará si se
quiere regenerar la base de datos y, antes de hacerlo, si se quiere guardar una
copia de seguridad. Regenerar elimina los datos actuales. `.env` se crea con
permisos privados y está excluido de Git.

Configura la clave en el entorno del proceso, por ejemplo:

```bash
export ENCRYPTION_KEY="$(openssl rand -hex 32)"
```

`DATABASE_URL` y `CORS_ORIGINS` son opcionales. En producción, guarda la clave
en un gestor de secretos o en la configuración protegida del servicio, no la
incluyas en el repositorio ni en logs, limita `CORS_ORIGINS` a los orígenes
necesarios y protege también la base de datos y sus copias. Perder o cambiar la
clave impide descifrar las fotos cifradas con la clave anterior.

## Diagramas

La arquitectura y los flujos de interacción están documentados por área en
[`doc/diagramas/auth`](doc/diagramas/auth),
[`doc/diagramas/users`](doc/diagramas/users) y
[`doc/diagramas/alum`](doc/diagramas/alum). El índice completo está en
[`doc/diagramas/README.md`](doc/diagramas/README.md).

---

## Frontend

### Ejecución y despliegue

1. Asegúrate de tener instalado **Flutter SDK (versión ^3.13.7)** y configurado en tu entorno (según especifica el `pubspec.yaml`, con dependencias como `http`, `go_router`, `provider` y `shared_preferences`).
2. Comprueba que el servidor del backend (API REST propia en Rust) esté en ejecución (puedes iniciarlo tal y como se detalla en la sección de [Documentación de la API](#documentación-de-la-api) ejecutando `cargo run --manifest-path api/Cargo.toml`).
3. **Configuración de red:** La URL base (`baseUrl`) se encuentra fija en `lib/api/api_client.dart`. Debes adaptarla según el dispositivo de ejecución:
   - Emulador Android: `http://10.0.2.2:3000`
   - Móvil físico: `http://IP-DE-TU-PC:3000`
   - Escritorio, iOS Simulator y Web: `http://localhost:3000`
4. Desde la raíz de la aplicación Flutter, instala las dependencias necesarias:
   ```bash
   flutter pub get
   ```
5. Ejecuta la aplicación en el dispositivo o emulador deseado:
   ```bash
   flutter run
   ```

---

### Estructura del proyecto (`lib/`)

La arquitectura del frontend está organizada de la siguiente manera:

```text
lib/
├── main.dart
├── router.dart
├── api/
│   └── api_client.dart
├── models/
│   ├── activity.dart
│   └── app_user.dart
├── screens/
│   ├── activities_screen.dart
│   ├── activity_form_screen.dart
│   ├── login_pictograms_screen.dart
│   ├── login_staff_screen.dart
│   ├── login_student_screen.dart
│   ├── login_username_screen.dart
│   ├── student_tutors_screen.dart
│   ├── tutor_home_screen.dart
│   ├── user_edit_screen.dart
│   ├── user_form_screen.dart
│   └── users_list_screen.dart
├── state/
│   └── session.dart
└── theme/
    └── theme_controller.dart
```

#### Descripción de archivos

* **`main.dart`**: Punto de entrada de la aplicación. Inicializa `ApiClient`, `Session` y `ThemeController`, exponiéndolos globalmente mediante `MultiProvider`. Configura `MaterialApp.router` con `GoRouter` y aplica la escala de texto y preferencias de animación globales.
* **`router.dart`**: Define las rutas y la lógica de redirección reactiva basada en el estado de sesión y los roles de usuario (administración a `/admin`, tutores a `/tutor`, alumnos a `/activities`).
* **`api/api_client.dart`**: Cliente HTTP que centraliza la comunicación con la API REST. Almacena el token de autenticación exclusivamente en memoria y traduce las respuestas fallidas en excepciones amables (`ApiException`).
* **`models/app_user.dart`**: Modela las entidades de usuario de la API e incluye el enumerado `UserRole` (`admin`, `student`, `teacher`, `family`) junto con los métodos de filtrado.
* **`models/activity.dart`**: Modela las actividades de la agenda, adaptando las fechas y horas al formato requerido por el backend (`DD/MM/AA` y `HH:MM`) y gestionando el orden cronológico.
* **`state/session.dart`**: Gestor de estado reactivo (`ChangeNotifier`) que ejecuta el flujo de inicio de sesión en tres pasos (`/auth/login`, `/auth/me`, `/users/{id}`) y administra el cierre de sesión.
* **`theme/theme_controller.dart`**: Administra la paleta de colores Material 3, la escala de tipografía y la accesibilidad de las animaciones.
* **`screens/activities_screen.dart`**: Pantalla que muestra las actividades diarias de un alumno, permitiendo marcarlas como completadas o eliminarlas de forma local, así como acceder al formulario de creación.
* **`screens/activity_form_screen.dart`**: Formulario para dar de alta o editar una actividad (HU-31 y HU-25) validando intervalos horarios y enviándolos a la API.
* **`screens/login_student_screen.dart`**: Pantalla principal de acceso para alumnos, ofreciendo autenticación por usuario/contraseña o mediante pictogramas.
* **`screens/login_username_screen.dart`**: Formulario de acceso del alumno utilizando credenciales de texto (HU-58).
* **`screens/login_pictograms_screen.dart`**: Interfaz de login para alumnos basada en la selección secuencial de pictogramas traducidos a texto para la autenticación.
* **`screens/login_staff_screen.dart`**: Formulario de acceso unificado para el personal de la plataforma: administración, profesores y familiares (HU-57).
* **`screens/student_tutors_screen.dart`**: Panel de administración para asignar tutores a un alumno mediante peticiones a `POST /alum` (HU-43).
* **`screens/tutor_home_screen.dart`**: Pantalla de bienvenida para los tutores que lista sus alumnos asignados mediante `GET /alum` para supervisar sus tareas (HU-31).
* **`screens/user_edit_screen.dart`**: Pantalla de administración para modificar los datos básicos y el rol de un usuario existente (HU-40 y HU-56).
* **`screens/user_form_screen.dart`**: Formulario para el registro de nuevos usuarios en la plataforma por parte de la administradora (HU-38).
* **`screens/users_list_screen.dart`**: Vista principal de administración (HU-56) con herramientas de búsqueda, filtrado por chips, accesos a tutores/actividades y edición de roles.

---

### Partes provisionales y estado del desarrollo

En la versión actual existen diversas limitaciones derivadas de la integración con el backend y componentes pendientes de definir:

| Ubicación / Pantalla | Funcionalidad / Elemento | Estado provisional / Pendiente |
| :--- | :--- | :--- |
| **`api/api_client.dart`** | `baseUrl` | Dirección fijada en código, requiere cambio manual según el entorno de ejecución. |
| **`api/api_client.dart`** | El campo `foto` | La OpenAPI especifica una lista de enteros, pero el backend espera Base64 (pendiente de unificación). |
| **`router.dart`** | Parámetro `studentName` | El nombre del alumno viaja en el objeto `extra` del router; se pierde al recargar directamente en web (pendiente consultar por ID). |
| **`screens/login_pictograms_screen.dart`** | Autenticación con pictogramas | Los iconos son de prueba (*placeholder*) y el formato de unión con guiones (`-`) es una suposición sin confirmar con el backend. |
| **`screens/login_staff_screen.dart`** | Recuperación de contraseña | El enlace "¿Has olvidado tu contraseña?" no realiza ninguna acción por falta de soporte en la API. |
| **`screens/users_list_screen.dart`** | Botón de eliminación ("X") | Carece de funcionalidad porque la API no provee un endpoint para borrar usuarios. |
| **`screens/user_form_screen.dart` y `user_edit_screen.dart`** | Campos de clase y foto | La gestión de clases y la subida de imágenes de perfil están pendientes de estandarización con el backend. |
| **`screens/activities_screen.dart`** | Persistencia de actividades y estado | Las acciones de marcar como hecha o eliminar operan solo localmente; la API no dispone de endpoints para borrar actividades ni guardar su estado. |
| **`screens/student_tutors_screen.dart`** | Listado de tutores asignados | La API carece de un endpoint para consultar o desasociar tutores previos, por lo que la vista solo muestra los añadidos durante la sesión actual. |
| **`screens/tutor_home_screen.dart`** | Pantalla de inicio del tutor | Funciona como marcador de sitio (*placeholder*) básico a la espera de iteraciones de diseño definitivo. |
