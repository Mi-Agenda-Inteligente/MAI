# MAI
Proyecto de prácticas de DGP y MDA

## Documentación de la API

**La documentación de la api se puede encontrar aquí (el enlace cambiará cada vez que cambie la api):** https://registry.scalar.com/share/apis/QOYYpSrhp6oaS96lL0Zx3

Para iniciar la API, ejecuta desde la raíz del proyecto:

```bash
cargo run --manifest-path api/Cargo.toml
```

Cuando el servidor esté ejecutándose, abre en el navegador:

<http://localhost:3000/docs>

Esta ruta muestra la documentación interactiva de la API generada a partir del
esquema OpenAPI.

## Diagramas

La arquitectura y los flujos de interacción están documentados por área en
[`doc/diagramas/auth`](doc/diagramas/auth) y
[`doc/diagramas/users`](doc/diagramas/users).

---

## Frontend
### Ejecución y despliegue

1. Asegúrate de tener **Flutter SDK** instalado y configurado en tu entorno.

2. Comprueba que el servidor del backend (API REST) esté en ejecución en `http://localhost:3000`.

3. Desde la raíz de la aplicación Flutter, instala las dependencias necesarias:

   ```bash
   flutter pub get
   ```

4. Ejecuta la aplicación en el dispositivo o emulador deseado:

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

│   ├── login_pictograms_screen.dart

│   ├── login_staff_screen.dart

│   ├── login_student_screen.dart

│   ├── login_username_screen.dart

│   ├── student_tutors_screen.dart

│   ├── tutor_home_screen.dart

│   ├── user_form_screen.dart

│   └── users_list_screen.dart

├── state/

│   └── session.dart

└── theme/

    └── theme_controller.dart

```



#### Descripción de archivos

* **`main.dart`**: Punto de entrada de la aplicación. Inicializa `ApiClient`, `Session` y `ThemeController`, exponiéndolos a toda la jerarquía de widgets mediante `MultiProvider`. Configura `MaterialApp.router` integrando `GoRouter` y aplica de forma global la escala de texto y las preferencias de animación definidas en el controlador del tema.

* **`router.dart`**: Define la configuración de navegación utilizando `go_router`. Controla la redirección reactiva de rutas en función del estado de autenticación y el rol del usuario (Administración redirige a `/admin`, Tutores a `/tutor` y Alumnos a `/activities`).

* **`api/api_client.dart`**: Cliente HTTP que gestiona la comunicación directa con la API REST (`http://localhost:3000`). Almacena el token Bearer exclusivamente en memoria y gestiona las llamadas de autenticación y administración de usuarios, traduciendo las respuestas fallidas en excepciones `ApiException` con mensajes amables.

* **`models/app_user.dart`**: Modela a los usuarios devueltos por la API REST. Incluye el enumerado `UserRole` (`admin`, `student`, `teacher`, `family`), métodos para mapear la respuesta JSON y un getter `filterKeys` utilizado en los filtros de la interfaz.

* **`models/activity.dart`**: Modelo local de datos para gestionar actividades (`id`, `title`, `description`, `time` y `done`).

* **`state/session.dart`**: Gestor de estado de la sesión activa (`ChangeNotifier`). Implementa el flujo de autenticación en tres pasos (`POST /auth/login`, `GET /auth/me` y `GET /users/{id}`), expone los roles y datos del usuario logueado y notifica al router ante cambios de estado o al cerrar sesión.

* **`theme/theme_controller.dart`**: Gestiona las preferencias visuales del usuario (color semilla del tema Material 3, escala tipográfica y activación/desactivación de animaciones) notificando los cambios en tiempo real.

* **`screens/login_student_screen.dart`**: Pantalla principal de autenticación para el alumnado. Ofrece acceso mediante usuario/contraseña o pictogramas, y contiene un enlace directo al login de personal.

* **`screens/login_username_screen.dart`**: Formulario de inicio de sesión para el alumno utilizando nombre de usuario y contraseña (HU-58).

* **`screens/login_pictograms_screen.dart`**: Interfaz de inicio de sesión para el alumno basada en la selección secuencial de pictogramas.

* **`screens/login_staff_screen.dart`**: Formulario de inicio de sesión para el personal de la plataforma: administración, profesores y familiares (HU-57).

* **`screens/users_list_screen.dart`**: Vista principal de la zona de administración (HU-56). Muestra el listado de usuarios con barra de búsqueda y filtros tipo chip. Permite modificar el rol de un usuario (HU-40) mediante diálogos de selección y actualización a través de la API (`changeRole`).

* **`screens/user_form_screen.dart`**: Formulario para la creación y alta de nuevos usuarios por parte de la administradora (HU-38). Valida que el nombre de usuario no esté duplicado antes de enviarlo a `POST /users`.

* **`screens/activities_screen.dart`**: Pantalla donde el alumno visualiza sus tareas diarias y puede marcarlas como completadas. Es accesible también por tutores/administradores para inspeccionar las actividades de un alumno concreto.

* **`screens/student_tutors_screen.dart`**: Vista de administración para consultar y gestionar la lista de tutores (profesores o familiares) asignados a un alumno específico (HU-43).

* **`screens/tutor_home_screen.dart`**: Pantalla inicial y de bienvenida para los usuarios con rol de tutor (profesor o familiar).

---

### Partes provisionales y estado del desarrollo

En la versión actual existen diversas funcionalidades provisionales, datos de prueba (*mock*) y puntos pendientes de integración directa con la API:

| Ubicación / Pantalla | Funcionalidad / Elemento | Estado provisional / Pendiente |

| :--- | :--- | :--- |

| **`api/api_client.dart`** | `baseUrl` | Dirección fijada en código (`http://localhost:3000`). |

| **`api/api_client.dart`** | Alta de usuario (`createUser`) | La API no documenta el tratamiento del código HTTP 409 al duplicar usuario; pendiente de prueba real en servidor. |

| **`router.dart`** | Parámetro `studentName` | El nombre del alumno llega mediante el objeto `extra` de `GoRouter`, por lo que se pierde al recargar en la web. Pendiente solicitar el nombre a la API con el `:id`. |

| **`router.dart`** | Edición de usuarios | Pendiente crear e integrar la ruta `/admin/users/:id/edit` (HU-40). |

| **`screens/login_pictograms_screen.dart`** | Autenticación con pictogramas | Pantalla en estado de *placeholder*. Utiliza un listado local de iconos/textos de prueba y carece de integración con la API. |

| **`screens/login_staff_screen.dart`** | Recuperación de contraseña | Enlace "¿Has olvidado tu contraseña?" sin acción asociada; pendiente de diseño y de endpoint en la API. |

| **`screens/users_list_screen.dart`** | Botón de eliminación ("X") | Botón sin acción asociada; la API no dispone de un endpoint para borrar usuarios. |

| **`screens/users_list_screen.dart`** | Edición mediante el botón Lápiz | Actualmente solo permite modificar el rol del usuario. Modificar nombre, clase y foto existe en la API (`updateUser`), pero falta implementar la pantalla dedicada. |

| **`screens/user_form_screen.dart`** | Campos adicionales de usuario | La pantalla no permite subir foto ni especificar campos como nombre completo o correo (la API actualmente solo gestiona `username`). Pendiente también la configuración de tipografía y colores (HU-21). |

| **`screens/user_form_screen.dart`** | Campo de clase | Pendiente definir la entidad `class` en el backend (la tabla de clases está vacía y el listado muestra "ninguna" aunque se envíe). |

| **`screens/activities_screen.dart`** | Carga y persistencia de actividades | Utiliza una lista estática local (`Activity`). Los botones para añadir, marcar como hecha o eliminar actividades no persisten cambios en la API por falta de endpoints. |

| **`screens/activities_screen.dart`** | Pictogramas de actividades | La tarjeta de actividad muestra un icono genérico de imagen (`Icons.image`) a la espera de integrar los pictogramas reales. |

| **`screens/student_tutors_screen.dart`** | Tutores asociados y candidatos | Utiliza datos de ejemplo codificados de forma estática (`_tutors` y `_allTutors`). Las acciones de asociar o desasociar no llaman a la API por falta de endpoints de tutoría. |

| **`screens/student_tutors_screen.dart`** | Asignación de tutor y detalle | El diseño del modal para añadir un tutor y el destino de la flecha de actividades del tutor son provisionales y no están prototipados en los bocetos. |

| **`screens/tutor_home_screen.dart`** | Inicio del tutor | Marcador de sitio (*placeholder*) simple. Pendiente de diseño definitivo y de la integración con un endpoint de "mis alumnos". |
