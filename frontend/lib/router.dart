import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'models/accessibility_personalization_options.dart';
import 'screens/activities_screen.dart';
import 'screens/activity_form_screen.dart';
import 'screens/agenda_screen.dart';
import 'screens/completed_activities_screen.dart';
import 'screens/login_pictograms_screen.dart';
import 'screens/login_staff_screen.dart';
import 'screens/login_student_screen.dart';
import 'screens/login_username_screen.dart';
import 'screens/plan_b_form_screen.dart';
import 'screens/plan_b_screen.dart';
import 'screens/plan_b_view_screen.dart';
import 'screens/student_accessibility_screen.dart';
import 'screens/student_home_screen.dart';
import 'screens/student_personalization_screen.dart';
import 'screens/student_settings_screen.dart';
import 'screens/student_tutors_screen.dart';
import 'screens/teacher_class_screen.dart';
import 'screens/tutor_home_screen.dart';
import 'screens/ui_pictos_preview_screen.dart';
import 'screens/user_edit_screen.dart';
import 'screens/user_form_screen.dart';
import 'screens/users_list_screen.dart';
import 'screens/welcome_screen.dart';
import 'state/session.dart';
import 'utils/class_utils.dart';
import 'widgets/student_shell.dart';

// region Rutas públicas

// Pantallas a las que se puede entrar sin haber iniciado sesión.
const _publicRoutes = {
  '/login',
  '/login/staff',
  '/login/username',
  '/login/pictograms',
};

// endregion

// region Paso 3 del alta/edición de alumnos

// Ruta de personalización, que cuelga de cada ruta de accesibilidad. Aquí se
// crea la cuenta o se guardan los cambios. Devuelve true si se guardó.
// `fallback` es la pantalla a la que se vuelve si se recarga la página (web)
// y `extra` se pierde.
// OJO: go_router ejecuta también el `redirect` de la ruta padre (accesibilidad)
// al ir a esta, por eso esos redirects aceptan los dos tipos de `extra`.
GoRoute _personalizationRoute(String Function(GoRouterState) fallback) {
  return GoRoute(
    path: 'personalization',
    redirect: (_, state) =>
        state.extra is PersonalizationArgs ? null : fallback(state),
    builder: (_, state) =>
        StudentPersonalizationScreen(args: state.extra as PersonalizationArgs),
  );
}

// endregion

/// Construye el router de la aplicación y sus redirecciones según la sesión.
GoRouter buildRouter(Session session) {
  return GoRouter(
    initialLocation: '/login',
    // El router se reevalúa cada vez que la sesión cambia (login o logout).
    refreshListenable: session,

    // region Redirecciones según sesión y rol
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isPublic = _publicRoutes.contains(loc);
      final studentHome = session.reminders ? '/home' : '/agenda';

      // Sin sesión: solo se puede estar en las pantallas de login.
      if (!session.loggedIn && !isPublic) return '/login';

      // Con sesión: no tiene sentido volver al login.
      // Administración -> lista de usuarios; tutores -> su inicio;
      // alumnos -> la bienvenida.
      if (session.loggedIn && isPublic) {
        if (session.isAdmin) return '/admin';
        if (session.isTutor) return '/tutor';
        return '/welcome';
      }

      // Un alumno no entra en la zona de personal.
      if (session.loggedIn &&
          !session.isStaff &&
          (loc.startsWith('/admin') || loc.startsWith('/tutor'))) {
        return studentHome;
      }

      // Si el alumno no tiene activados los recordatorios, no puede ver /home.
      if (session.loggedIn &&
          !session.isStaff &&
          !session.reminders &&
          loc == '/home') {
        return '/agenda';
      }

      // "Ajustes" (personalización del alumno): solo para alumnos con la
      // independencia en "Avanzado" (`isCapable`). Los demás van a su inicio.
      if (session.loggedIn &&
          !session.isStaff &&
          !session.isCapable &&
          loc == '/settings') {
        return studentHome;
      }

      // La bienvenida, la pantalla de inicio, la agenda, la semana y las
      // completadas son solo para alumnos: el personal va a la suya.
      if (session.loggedIn &&
          session.isStaff &&
          (loc == '/welcome' ||
              loc == '/home' ||
              loc == '/agenda' ||
              loc == '/week' ||
              loc == '/activities/completed' ||
              loc == '/settings')) {
        return session.isAdmin ? '/admin' : '/tutor';
      }

      // La lista de usuarios (GET /users) es solo de administración.
      // Un tutor que llegue a /admin va a su pantalla de inicio.
      if (session.loggedIn && !session.isAdmin && loc == '/admin') {
        return '/tutor';
      }

      // Crear y editar usuarios: solo administración. Incluye la segunda
      // pantalla del alta de alumnos (/admin/users/new/accessibility).
      if (session.loggedIn &&
          !session.isAdmin &&
          (loc.startsWith('/admin/users/new') || loc.contains('/edit'))) {
        return '/tutor';
      }

      // Crear alumnos desde el inicio del tutor: solo profesores. La
      // administradora va a su listado y los familiares, a su inicio.
      // Incluye la segunda pantalla (/tutor/users/new/accessibility).
      if (session.loggedIn &&
          !session.isTeacher &&
          loc.startsWith('/tutor/users/new')) {
        return session.isAdmin ? '/admin' : '/tutor';
      }

      // Editar las opciones de un alumno desde el inicio del tutor: solo
      // profesores. Incluye la pantalla de personalización
      // (/tutor/students/:id/accessibility/personalization).
      if (session.loggedIn &&
          !session.isTeacher &&
          loc.startsWith('/tutor/students/') &&
          loc.contains('/accessibility')) {
        return session.isAdmin ? '/admin' : '/tutor';
      }

      // Vista de clase del profesor: solo profesores.
      if (session.loggedIn &&
          !session.isTeacher &&
          loc.startsWith('/tutor/classes/')) {
        return session.isAdmin ? '/admin' : '/tutor';
      }

      // Sin redirección: se muestra la ruta pedida.
      return null;
    },

    // endregion

    // region Rutas
    routes: [
      // region Login

      // Login (por defecto, el del alumno) y sus variantes.
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginStudentScreen(),
        routes: [
          // HU-57: login del personal.
          GoRoute(path: 'staff', builder: (_, _) => const LoginStaffScreen()),
          // HU-58: login del alumno con usuario y contraseña.
          GoRoute(
            path: 'username',
            builder: (_, _) => const LoginUsernameScreen(),
          ),
          // Login del alumno con pictogramas (placeholder, sin API).
          GoRoute(
            path: 'pictograms',
            builder: (_, _) => const LoginPictogramsScreen(),
          ),
        ],
      ),

      // endregion

      // region Revisión de pictogramas (solo en desarrollo)

      // Enseña cada pictograma de la interfaz con su palabra de búsqueda y su
      // id de ARASAAC, para elegir cuáles se entienden y fijarlos en
      // widgets/ui_pictos.dart. Solo existe al ejecutar en modo debug.
      if (kDebugMode)
        GoRoute(
          path: '/pictos',
          builder: (_, _) => const UiPictosPreviewScreen(),
        ),

      // endregion

      // region Bienvenida

      // Bienvenida del alumno, justo después de iniciar sesión.
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),

      // endregion

      // region Alumno (con barra inferior fija)
      ShellRoute(
        builder: (context, state, child) =>
            StudentShell(path: state.uri.path, child: child),
        routes: [
          // Inicio del alumno: sus próximas actividades y botones de acceso.
          GoRoute(path: '/home', builder: (_, _) => const StudentHomeScreen()),

          // Hoy: el día actual dividido en franjas de media hora.
          GoRoute(
            path: '/agenda',
            builder: (_, state) => AgendaScreen(
              week: false,
              adding: state.uri.queryParameters['mode'] == 'add',
            ),
          ),

          // Semana: un día cada vez, con flechas para cambiar de día.
          GoRoute(
            path: '/week',
            builder: (_, state) => AgendaScreen(
              week: true,
              adding: state.uri.queryParameters['mode'] == 'add',
            ),
          ),

          // HU-23 (CA-02): tareas que el alumno ya ha completado.
          GoRoute(
            path: '/activities/completed',
            builder: (_, _) => const CompletedActivitiesScreen(),
          ),

          // Ajustes: personalización del alumno (solo con independencia
          // "Avanzado"; lo vigila el redirect de arriba).
          GoRoute(
            path: '/settings',
            builder: (_, _) => const StudentSettingsScreen(),
          ),
        ],
      ),

      // endregion

      // region Actividades (fuera de la barra inferior)

      // Actividades del alumno en forma de lista y formulario de alta/edición.
      GoRoute(
        path: '/activities',
        builder: (_, _) => const ActivitiesScreen(),
        routes: [
          // Plan B de una actividad, para el alumno. El id va en la ruta.
          GoRoute(
            path: 'planb/:id',
            redirect: (_, state) =>
                int.tryParse(state.pathParameters['id'] ?? '') == null
                ? (session.reminders ? '/home' : '/agenda')
                : null,
            builder: (_, state) =>
                PlanBViewScreen(planId: int.parse(state.pathParameters['id']!)),
          ),

          // HU-31 y HU-25: formulario para crear (o editar) una actividad.
          // Lo pueden abrir alumnos, tutores y administración. Los datos
          // (alumno y, si se edita, la actividad) llegan en `extra`.
          GoRoute(
            path: 'form',
            // Si se recarga la página (web), `extra` se pierde y no se sabe
            // de qué alumno es: se vuelve al inicio de cada rol.
            redirect: (_, state) {
              if (state.extra is ActivityFormArgs) return null;
              if (session.isAdmin) return '/admin';
              if (session.isTutor) return '/tutor';
              return session.reminders ? '/home' : '/agenda';
            },
            builder: (_, state) {
              final args = state.extra as ActivityFormArgs;
              return ActivityFormScreen(
                studentId: args.studentId,
                classId: args.classId,
                activity: args.activity,
                slot: args.slot,
                simple: args.simple,
                tutor: args.tutor,
              );
            },
          ),
        ],
      ),

      // endregion

      // region Tutor (profesor o familiar)

      // Inicio del tutor: lista de sus alumnos y clases.
      GoRoute(
        path: '/tutor',
        builder: (_, _) => const TutorHomeScreen(),
        routes: [
          // Vista de una clase del profesor: miembros, tareas y añadir tarea.
          GoRoute(
            path: 'classes/detail',
            redirect: (_, state) =>
                state.extra is SchoolClass ? null : '/tutor',
            builder: (_, state) =>
                TeacherClassScreen(schoolClass: state.extra as SchoolClass),
          ),

          // Planes B del tutor: lista y formulario de alta/edición. El
          // formulario devuelve true al volver si se guardó algo.
          GoRoute(
            path: 'planb',
            builder: (_, _) => const PlanBScreen(),
            routes: [
              GoRoute(
                path: 'form',
                // Si se recarga la página (web), `extra` se pierde: se vuelve
                // a la lista.
                redirect: (_, state) =>
                    state.extra is PlanBFormArgs ? null : '/tutor/planb',
                builder: (_, state) =>
                    PlanBFormScreen(plan: (state.extra as PlanBFormArgs).plan),
              ),
            ],
          ),

          // Agenda de un alumno del tutor. El id va en la ruta y el nombre
          // llega en `extra`.
          GoRoute(
            path: 'students/:id/agenda',
            builder: (_, state) => AgendaScreen(
              studentId: state.pathParameters['id'],
              // Si se recarga la página (web), `extra` se pierde.
              // TODO: pedir el nombre a la API con el :id.
              studentName: (state.extra as String?) ?? 'este alumno',
            ),
          ),

          // HU-31: actividades de un alumno del tutor. El id va en la ruta
          // y el nombre llega en `extra`.
          GoRoute(
            path: 'students/:id/activities',
            builder: (_, state) => ActivitiesScreen(
              studentId: state.pathParameters['id'],
              // Si se recarga la página (web), `extra` se pierde.
              // TODO: pedir el nombre a la API con el :id.
              studentName: (state.extra as String?) ?? 'este alumno',
            ),
          ),

          // HU-36: el profesor edita las opciones de accesibilidad y de
          // personalización de uno de sus alumnos. Es el mismo par de
          // pantallas del alta, pero aquí solo se guardan las opciones. El id
          // va en la ruta y los datos (nombre, valores actuales y qué hacer al
          // confirmar) llegan en `extra`. Devuelve true si se guardó.
          GoRoute(
            path: 'students/:id/accessibility',
            // Si se recarga la página (web), `extra` se pierde: se vuelve al
            // inicio del tutor.
            redirect: (_, state) =>
                (state.extra is AccessibilityArgs ||
                    state.extra is PersonalizationArgs)
                ? null
                : '/tutor',
            builder: (_, state) => StudentAccessibilityScreen(
              args: state.extra as AccessibilityArgs,
            ),
            routes: [_personalizationRoute((_) => '/tutor')],
          ),

          // HU-59: alta de alumnos por parte del profesor. Reutiliza el
          // formulario de la administradora, pero en modo "solo alumnos".
          // Devuelve true al volver si se creó la cuenta.
          GoRoute(
            path: 'users/new',
            builder: (_, _) => const UserFormScreen(studentOnly: true),
            routes: [
              // Segundo paso del alta de un alumno: opciones de accesibilidad.
              // Aquí se crea la cuenta. Devuelve true si se creó.
              GoRoute(
                path: 'accessibility',
                // Si se recarga la página (web), `extra` se pierde: se vuelve
                // al primer paso.
                redirect: (_, state) =>
                    (state.extra is AccessibilityArgs ||
                        state.extra is PersonalizationArgs)
                    ? null
                    : '/tutor/users/new',
                builder: (_, state) => StudentAccessibilityScreen(
                  args: state.extra as AccessibilityArgs,
                ),
                routes: [_personalizationRoute((_) => '/tutor/users/new')],
              ),
            ],
          ),
        ],
      ),

      // endregion

      // region Zona de personal

      // Lista de usuarios (solo administración) y lo que cuelga de ella.
      GoRoute(
        path: '/admin',
        builder: (_, _) => const UsersListScreen(),
        routes: [
          // HU-38: alta de usuario (solo administración, lo vigila el
          // redirect de arriba). Devuelve true al volver si se creó alguien,
          // para que la lista se recargue.
          GoRoute(
            path: 'users/new',
            builder: (_, _) => const UserFormScreen(),
            routes: [
              // Segundo paso del alta de un alumno: opciones de accesibilidad.
              // Aquí se crea la cuenta. Devuelve true si se creó.
              GoRoute(
                path: 'accessibility',
                // Si se recarga la página (web), `extra` se pierde: se vuelve
                // al primer paso.
                redirect: (_, state) =>
                    (state.extra is AccessibilityArgs ||
                        state.extra is PersonalizationArgs)
                    ? null
                    : '/admin/users/new',
                builder: (_, state) => StudentAccessibilityScreen(
                  args: state.extra as AccessibilityArgs,
                ),
                routes: [_personalizationRoute((_) => '/admin/users/new')],
              ),
            ],
          ),
          // Actividades de un alumno concreto. El id va en la ruta y el
          // nombre llega en `extra`.
          GoRoute(
            path: 'users/:id/activities',
            builder: (_, state) => ActivitiesScreen(
              studentId: state.pathParameters['id'],
              studentName: state.extra as String?,
            ),
          ),
          // HU-43: tutores de un alumno. El nombre llega en `extra`.
          GoRoute(
            path: 'users/:id/tutors',
            builder: (_, state) => StudentTutorsScreen(
              // Si se recarga la página (web), `extra` se pierde.
              // TODO: pedir el nombre a la API con el :id.
              studentName: (state.extra as String?) ?? 'este alumno',
            ),
          ),
          // HU-40 y HU-56: editar un usuario (nombre, rol y clase). Solo
          // administración, lo vigila el redirect de arriba. Devuelve true
          // al volver si se guardó algo, para que la lista se recargue.
          GoRoute(
            path: 'users/:id/edit',
            builder: (_, state) =>
                UserEditScreen(userId: state.pathParameters['id']!),
            routes: [
              // Al pasar un usuario a Alumno hay que elegir sus opciones de
              // accesibilidad (igual que en el alta). Aquí se guardan el
              // cambio de rol y las opciones. Devuelve true si se guardó.
              GoRoute(
                path: 'accessibility',
                // Si se recarga la página (web), `extra` se pierde: se vuelve
                // a la edición del usuario.
                redirect: (_, state) =>
                    (state.extra is AccessibilityArgs ||
                        state.extra is PersonalizationArgs)
                    ? null
                    : '/admin/users/${state.pathParameters['id']}/edit',
                builder: (_, state) => StudentAccessibilityScreen(
                  args: state.extra as AccessibilityArgs,
                ),
                routes: [
                  _personalizationRoute(
                    (state) =>
                        '/admin/users/${state.pathParameters['id']}/edit',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),

      // endregion
    ],

    // endregion
  );
}
