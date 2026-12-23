# Diagramas

La documentación se organiza por área funcional y refleja el código actual del
repositorio.

## Backend (API Rust)

- [`api/componentes.puml`](api/componentes.puml): diagrama UML de componentes
  de la API y módulos internos.

### Autenticación

- [`auth/`](auth/README.md): autenticación, login, logout, identidad y sesiones
  Bearer.
  - [`clases.md`](auth/clases.md): clases y DTOs de autenticación.
  - [`login.mmd`](auth/login.mmd): creación de una sesión Bearer.
  - [`logout.mmd`](auth/logout.mmd): invalidación de una sesión.
  - [`me.mmd`](auth/me.mmd): consulta del usuario autenticado.

### Usuarios

- [`users/`](users/README.md): creación, consulta, actualización y
  administración de usuarios.
  - [`clases.md`](users/clases.md) y [`clases.mmd`](users/clases.mmd): clases,
    DTOs, repositorios y permisos de usuarios.
  - [`crear_cuenta.mmd`](users/crear_cuenta.mmd): `POST /users` (alta
    administrativa y por profesores).
  - [`consultar_usuarios.mmd`](users/consultar_usuarios.mmd): `GET /users` con
    filtros.
  - [`consultar_usuario.mmd`](users/consultar_usuario.mmd): `GET /users/{id}`
    con foto y opciones.
  - [`actualizar_usuario.mmd`](users/actualizar_usuario.mmd): modificación de
    datos y opciones.
  - [`cambiar_contrasena.mmd`](users/cambiar_contrasena.mmd):
    `POST /users/{id}/password`.
  - [`cambiar_rol.mmd`](users/cambiar_rol.mmd): `POST /users/{id}/role`.
  - [`eliminar_usuario.mmd`](users/eliminar_usuario.mmd): `DELETE /users/{id}`.
  - [`clases_usuario.mmd`](users/clases_usuario.mmd):
    `POST/DELETE /users/{id}/classes` y
    `POST/DELETE /users/{id}/classes/{class_id}`.
  - [`alum.mmd`](users/alum.mmd): gestión de alumnos tutorizados (`GET /alum` y
    `POST /alum`).

### Alumnos y actividades

- [`alum/`](alum/README.md): actividades y tutorías de los alumnos.
  - [`clases.mmd`](alum/clases.mmd): clases y DTOs de alumnos y actividades.
  - [`listar_actividades.mmd`](alum/listar_actividades.mmd):
    `GET /alum/{id}/act` con filtro opcional por rango de fechas.
  - [`consultar_actividad.mmd`](alum/consultar_actividad.mmd):
    `GET /alum/{id}/act/{idAct}`.
  - [`crear_actividad.mmd`](alum/crear_actividad.mmd):
    `POST /alum/{id}/act`.
  - [`actualizar_actividad.mmd`](alum/actualizar_actividad.mmd):
    `POST /alum/{id}/act/{idAct}`.
  - [`completar_actividad.mmd`](alum/completar_actividad.mmd):
    `POST /alum/{id}/act/{idAct}/completa`.
  - [`eliminar_actividad.mmd`](alum/eliminar_actividad.mmd):
    `DELETE /alum/{id}/act/{idAct}`.
  - [`consultar_alumnos.mmd`](alum/consultar_alumnos.mmd): `GET /alum`.
  - [`asignar_alumno.mmd`](alum/asignar_alumno.mmd): `POST /alum`.
  - [`consultar_tutores.mmd`](alum/consultar_tutores.mmd):
    `GET /alum/{id}/tutores`.

### Clases

- [`classes/`](classes/README.md): clases y actividades asociadas a clases.
  - [`clases.mmd`](classes/clases.mmd): DTOs, handlers, módulos y repositorio de
    clases y actividades de clase.
  - [`gestion_clases.mmd`](classes/gestion_clases.mmd): `GET/POST /class`,
    `GET/PATCH/PUT/DELETE /class/{id}`, `GET/POST/DELETE /class/{id}/prof` y
    `/class/{id}/alum`.
  - [`actividades_clase.mmd`](classes/actividades_clase.mmd):
    `GET/POST /class/{id}/act` y `GET/POST/DELETE /class/{id}/act/{idAct}`.

### Comedor

- [`comedor/`](comedor/README.md): menús de alumnos y tipos de menú.
  - [`clases.mmd`](comedor/clases.mmd): DTOs, handlers, control de acceso y
    repositorios de menús de alumnos y tipos de menú.
  - [`menus_alumnos.mmd`](comedor/menus_alumnos.mmd): `GET /act/comedor` y
    `POST /act/comedor/{id_alum}`.
  - [`tipos_menu.mmd`](comedor/tipos_menu.mmd): `GET/POST /act/menu/types` y
    `POST/DELETE /act/menu/types/{id}`.

### Menús entregados

- [`menu/`](menu/README.md): reparto de menús a alumnos.
  - [`clases.mmd`](menu/clases.mmd): DTOs, handlers, acceso y repositorio.
  - [`entregados.mmd`](menu/entregados.mmd): `GET /act/menu` y
    `POST /act/menu/{id_alum}`.

### Actividades administrativas y Plan B

- [`activities/`](activities/README.md): actividades administrativas, tipos de
  actividad y Plan B.
  - [`clases.mmd`](activities/clases.mmd): DTOs, handlers, módulos y
    repositorios de actividades administrativas, tipos de actividad y Plan B.
  - [`listar_actividades_admin.mmd`](activities/listar_actividades_admin.mmd):
    `GET /act`.
  - [`crear_actividad_admin.mmd`](activities/crear_actividad_admin.mmd):
    `POST /act`.
  - [`tipos_actividad.mmd`](activities/tipos_actividad.mmd):
    `GET/POST /act/types` y `GET/POST/DELETE /act/types/{id}`.
  - [`planb.mmd`](activities/planb.mmd): `GET/POST /act/planb` y
    `GET/POST/DELETE /act/planb/{id}`.

## Frontend (Flutter)

- [`frontend/clases/`](frontend/clases/): diagramas de clases de la app.
  - [`01_vision_general.mmd`](frontend/clases/01_vision_general.mmd): visión
    general de la app, sesión, tema y arranque.
  - [`02_main.mmd`](frontend/clases/02_main.mmd): `main.dart`.
  - [`03_router_clases.mmd`](frontend/clases/03_router_clases.mmd): rutas,
    `GoRouter`, `ShellRoute` y redirecciones.
  - [`04_session.mmd`](frontend/clases/04_session.mmd): estado de sesión y
    opciones derivadas del usuario.
  - [`05_api_client_clases.mmd`](frontend/clases/05_api_client_clases.mmd):
    modelos y métodos de `ApiClient`.
  - [`06_app_user.mmd`](frontend/clases/06_app_user.mmd): `AppUser`,
    `UserRole` y `SchoolClass`.
  - [`07_activity.mmd`](frontend/clases/07_activity.mmd): `Activity`,
    codificación de texto y pictogramas, fechas y horas.
  - [`08_theme_controller.mmd`](frontend/clases/08_theme_controller.mmd):
    `ThemeController` y temas.
  - [`09_login_student_screen.mmd`](frontend/clases/09_login_student_screen.mmd):
    selección inicial de login del alumno.
  - [`10_student_accessibility_screen.mmd`](frontend/clases/10_student_accessibility_screen.mmd):
    configuración de accesibilidad del alumno.
  - [`11_student_personalization_screen.mmd`](frontend/clases/11_student_personalization_screen.mmd):
    configuración de personalización del alumno.
  - [`13_users_list_screen.mmd`](frontend/clases/13_users_list_screen.mmd):
    listado de usuarios, filtros y accesos de administración.
  - [`14_user_form_screen.mmd`](frontend/clases/14_user_form_screen.mmd): alta
    de usuarios y alumnos.
  - [`15_user_edit_screen.mmd`](frontend/clases/15_user_edit_screen.mmd):
    edición de usuarios.
  - [`16_student_tutors_screen.mmd`](frontend/clases/16_student_tutors_screen.mmd):
    tutores de un alumno.
  - [`17_tutor_home_screen.mmd`](frontend/clases/17_tutor_home_screen.mmd):
    inicio del tutor (alumnos y clases).
  - [`18_activities_screen.mmd`](frontend/clases/18_activities_screen.mmd):
    listado de actividades y `ActivityCard`.
  - [`19_activity_form_screen.mmd`](frontend/clases/19_activity_form_screen.mmd):
    formulario de creación y edición de actividades.
  - [`20_student_home_screen.mmd`](frontend/clases/20_student_home_screen.mmd):
    inicio del alumno con próximas actividades.
  - [`21_agenda_screen.mmd`](frontend/clases/21_agenda_screen.mmd): agenda
    diaria/semanal, vista alumno y vista tutor.
  - [`22_completed_activities_screen.mmd`](frontend/clases/22_completed_activities_screen.mmd):
    tareas completadas del alumno.
  - [`23_class_screen.mmd`](frontend/clases/23_class_screen.mmd): gestión de
    clases y miembros (`ClassesScreen`).
  - [`24_teacher_class_screen.mmd`](frontend/clases/24_teacher_class_screen.mmd):
    vista de una clase por su profesor.
  - [`25_center_tasks_screen.mmd`](frontend/clases/25_center_tasks_screen.mmd):
    tareas del centro y asignaciones.
  - [`26_assign_center_tasks_screen.mmd`](frontend/clases/26_assign_center_tasks_screen.mmd):
    selección de alumno para una tarea del centro.
  - [`27_center_task_schedule_screen.mmd`](frontend/clases/27_center_task_schedule_screen.mmd):
    calendario y horario de asignación de tareas del centro.
  - [`28_dining_room_classes_screen.mmd`](frontend/clases/28_dining_room_classes_screen.mmd):
    clases del comedor.
  - [`29_dining_room_students_screen.mmd`](frontend/clases/29_dining_room_students_screen.mmd):
    alumnos y menús por clase del comedor.
  - [`30_menu_types_screen.mmd`](frontend/clases/30_menu_types_screen.mmd):
    gestión de tipos de menú desde administración.
  - [`31_login_pictos.mmd`](frontend/clases/31_login_pictos.mmd): login con
    pictogramas y `PictoSequencePicker`.
  - [`32_task_pictos.mmd`](frontend/clases/32_task_pictos.mmd): catálogo de
    pictogramas de tareas.
  - [`33_ui_pictos.mmd`](frontend/clases/33_ui_pictos.mmd): catálogo de
    pictogramas de interfaz.
  - [`34_complete_activity_dialogs.mmd`](frontend/clases/34_complete_activity_dialogs.mmd):
    diálogos y celebración al completar actividades.
  - [`35_discard_activity_dialogs.mmd`](frontend/clases/35_discard_activity_dialogs.mmd):
    diálogos de descarte de actividades.
  - [`36_navigation_widgets.mmd`](frontend/clases/36_navigation_widgets.mmd):
    botones de navegación y `PictoLabel`.
  - [`37_mascot.mmd`](frontend/clases/37_mascot.mmd): mascota `Pet`.
  - [`38_class_utils.mmd`](frontend/clases/38_class_utils.mmd): utilidades de
    clases (`class_utils`).
  - [`39_picto_speech.mmd`](frontend/clases/39_picto_speech.mmd): voz de
    pictogramas (`PictoSpeech`).
  - [`40_accessibility_options.mmd`](frontend/clases/40_accessibility_options.mmd):
    modelos de opciones de accesibilidad y personalización.
  - [`41_welcome_preview.mmd`](frontend/clases/41_welcome_preview.mmd):
    `WelcomeScreen` y vista previa de bienvenida.
  - [`42_plan_b.mmd`](frontend/clases/42_plan_b.mmd): `PlanBScreen`, `PlanB` y
    tarjetas de planes B del tutor.
  - [`43_plan_b_form_screen.mmd`](frontend/clases/43_plan_b_form_screen.mmd):
    alta y edición de planes B.
  - [`44_plan_b_view_screen.mmd`](frontend/clases/44_plan_b_view_screen.mmd):
    vista del Plan B de una actividad para el alumno.
  - [`45_menu_delivery_classes_screen.mmd`](frontend/clases/45_menu_delivery_classes_screen.mmd):
    reparto de menús por clase.
  - [`46_menu_delivery_students_screen.mmd`](frontend/clases/46_menu_delivery_students_screen.mmd):
    alumnos y entrega de menús de una clase.
  - [`47_admin_menu_delivery_screen.mmd`](frontend/clases/47_admin_menu_delivery_screen.mmd):
    consulta administrativa del reparto de menús.
  - [`48_admin_dining_annotations_screen.mmd`](frontend/clases/48_admin_dining_annotations_screen.mmd):
    anotaciones de comedor de administración.
  - [`49_student_settings_screen.mmd`](frontend/clases/49_student_settings_screen.mmd):
    ajustes de personalización del alumno.
  - [`50_faded_text.mmd`](frontend/clases/50_faded_text.mmd): `FadedText`, texto
    con fundido para títulos largos.
  - [`51_app_notice.mmd`](frontend/clases/51_app_notice.mmd): avisos emergentes
    (`showAppNotice`).

### Historias de usuario (HU)

- [`frontend/HU/HU-01.mmd`](frontend/HU/HU-01.mmd): inicio de sesión.
- [`frontend/HU/HU-02.mmd`](frontend/HU/HU-02.mmd): cierre de sesión.
- [`frontend/HU/HU-04.mmd`](frontend/HU/HU-04.mmd): consulta de tareas por un
  familiar.
- [`frontend/HU/HU-05.mmd`](frontend/HU/HU-05.mmd): adaptación familiar con
  texto y pictogramas.
- [`frontend/HU/HU-08.mmd`](frontend/HU/HU-08.mmd): familiar asocia un plan B a
  actividades.
- [`frontend/HU/HU-09.mmd`](frontend/HU/HU-09.mmd): familiar hace seguimiento
  de tareas realizadas de forma independiente.
- [`frontend/HU/HU-15.mmd`](frontend/HU/HU-15.mmd): vuelta atrás y deshacer
  acciones.
- [`frontend/HU/HU-18.mmd`](frontend/HU/HU-18.mmd): consulta de la secuencia
  diaria de tareas.
- [`frontend/HU/HU-20.mmd`](frontend/HU/HU-20.mmd): combinación de texto y
  pictogramas en actividades.
- [`frontend/HU/HU-23.mmd`](frontend/HU/HU-23.mmd): confirmación y celebración
  al completar una tarea.
- [`frontend/HU/HU-25.mmd`](frontend/HU/HU-25.mmd): marcar tareas como
  completadas.
- [`frontend/HU/HU-31.mmd`](frontend/HU/HU-31.mmd): personalización del alumno.
- [`frontend/HU/HU-32.mmd`](frontend/HU/HU-32.mmd): asignación de pictogramas
  por el profesor.
- [`frontend/HU/HU-34.mmd`](frontend/HU/HU-34.mmd): supervisión ocasional de la agenda de un
  alumno por el profesor.
- [`frontend/HU/HU-35.mmd`](frontend/HU/HU-35.mmd): uso móvil para gestionar perfiles y
  supervisar al alumno.
- [`frontend/HU/HU-36.mmd`](frontend/HU/HU-36.mmd): edición de accesibilidad y
  personalización de un alumno por su profesor.
- [`frontend/HU/HU-38.mmd`](frontend/HU/HU-38.mmd): gestión de tutores de un
  alumno.
- [`frontend/HU/HU-40.mmd`](frontend/HU/HU-40.mmd): edición de un usuario por
  la administradora.
- [`frontend/HU/HU-41.mmd`](frontend/HU/HU-41.mmd): asignación de alumnos a una clase.
- [`frontend/HU/HU-42.mmd`](frontend/HU/HU-42.mmd): asignación de profesores a una clase.
- [`frontend/HU/HU-43.mmd`](frontend/HU/HU-43.mmd): eliminar usuarios.
- [`frontend/HU/HU-44.mmd`](frontend/HU/HU-44.mmd): modificación de datos de
  usuario por la administradora.
- [`frontend/HU/HU-45.mmd`](frontend/HU/HU-45.mmd): dar de baja o eliminar la
  cuenta de un usuario.
- [`frontend/HU/HU-47.mmd`](frontend/HU/HU-47.mmd): revisión y adaptación de
  opciones de un alumno por la administradora.
- [`frontend/HU/HU-48.mmd`](frontend/HU/HU-48.mmd): asignación de tareas de la escuela a
  uno o varios estudiantes.
- [`frontend/HU/HU-50.mmd`](frontend/HU/HU-50.mmd): adaptación de tareas por el
  alumno con independencia.
- [`frontend/HU/HU-51.mmd`](frontend/HU/HU-51.mmd): descarte confirmado de una
  tarea por el alumno.
- [`frontend/HU/HU-52.mmd`](frontend/HU/HU-52.mmd): ver actividades según el
  rol.
- [`frontend/HU/HU-53.mmd`](frontend/HU/HU-53.mmd): eliminar una actividad
  desde la vista de staff.
- [`frontend/HU/HU-54.mmd`](frontend/HU/HU-54.mmd): cambio de contraseña; API
  disponible y pantalla Flutter pendiente.
- [`frontend/HU/HU-55.mmd`](frontend/HU/HU-55.mmd): modificación de tareas por
  un tutor.
- [`frontend/HU/HU-56.mmd`](frontend/HU/HU-56.mmd): editar nombre de usuario
  desde administración.
- [`frontend/HU/HU-57.mmd`](frontend/HU/HU-57.mmd): inicio de sesión de
  administrador, profesor o familiar.
- [`frontend/HU/HU-58a_usuario_contrasena.mmd`](frontend/HU/HU-58a_usuario_contrasena.mmd):
  inicio de sesión del alumno con usuario y contraseña.
- [`frontend/HU/HU-58b_pictogramas.mmd`](frontend/HU/HU-58b_pictogramas.mmd):
  inicio de sesión del alumno con pictogramas.
- [`frontend/HU/HU-59.mmd`](frontend/HU/HU-59.mmd): alta de un alumno por su
  profesor con opciones de accesibilidad y personalización.
- [`frontend/HU/HU-60.mmd`](frontend/HU/HU-60.mmd): familiar enlaza su cuenta con la del
  niño para ver y modificar su agenda.
- [`frontend/HU/HU-68.mmd`](frontend/HU/HU-68.mmd): mascota bonita de la agenda (Pet).
- [`frontend/HU/HU-69.mmd`](frontend/HU/HU-69.mmd): escuchar los nombres de los pictogramas (PictoSpeech).
- [`frontend/HU/HU-70.mmd`](frontend/HU/HU-70.mmd): interfaz amigable y fácil de usar.

### Flujos de la app

- [`frontend/flujos/01_bienvenida.mmd`](frontend/flujos/01_bienvenida.mmd):
  bienvenida del alumno (`WelcomeScreen`).
- [`frontend/flujos/02_inicio_alumno.mmd`](frontend/flujos/02_inicio_alumno.mmd):
  inicio del alumno (`StudentHomeScreen`).
- [`frontend/flujos/03_agenda_semana.mmd`](frontend/flujos/03_agenda_semana.mmd):
  agenda diaria y semanal (`AgendaScreen`).
- [`frontend/flujos/04_tareas_completadas.mmd`](frontend/flujos/04_tareas_completadas.mmd):
  tareas completadas del alumno.
- [`frontend/flujos/05_gestion_clases.mmd`](frontend/flujos/05_gestion_clases.mmd):
  gestión de clases (`ClassesScreen`).
- [`frontend/flujos/06_vista_clase_profesor.mmd`](frontend/flujos/06_vista_clase_profesor.mmd):
  vista de una clase por su profesor (`TeacherClassScreen`).
- [`frontend/flujos/07_tareas_centro.mmd`](frontend/flujos/07_tareas_centro.mmd):
  tareas del centro y asignaciones (`CenterTasksScreen`).
- [`frontend/flujos/08_asignar_tarea_centro.mmd`](frontend/flujos/08_asignar_tarea_centro.mmd):
  elegir alumno para una tarea del centro.
- [`frontend/flujos/09_horario_tarea_centro.mmd`](frontend/flujos/09_horario_tarea_centro.mmd):
  horario de asignación de una tarea del centro.
- [`frontend/flujos/10_comedor_menus.mmd`](frontend/flujos/10_comedor_menus.mmd):
  comedor de alumnos (`DiningRoomClassesScreen` y
  `DiningRoomStudentsScreen`).
- [`frontend/flujos/11_menus_entregados.mmd`](frontend/flujos/11_menus_entregados.mmd):
  reparto de menús entregados (`MenuDeliveryClassesScreen`,
  `MenuDeliveryStudentsScreen` y `AdminMenuDeliveryScreen`).
- [`frontend/flujos/12_tipos_menu.mmd`](frontend/flujos/12_tipos_menu.mmd):
  gestión de tipos de menú (`MenuTypesScreen`).
- [`frontend/flujos/13_planes_b.mmd`](frontend/flujos/13_planes_b.mmd): planes B
  del tutor, asociación a actividades y vista del alumno.
- [`frontend/flujos/14_ajustes_alumno.mmd`](frontend/flujos/14_ajustes_alumno.mmd):
  ajustes de personalización del alumno (`StudentSettingsScreen`).
- [`frontend/flujos/15_anotaciones_comedor.mmd`](frontend/flujos/15_anotaciones_comedor.mmd):
  anotaciones de comedor de administración
  (`AdminDiningAnnotationsScreen`).
