import 'package:go_router/go_router.dart';
import 'screens/activities_screen.dart';
import 'screens/login_pictograms_screen.dart';
import 'screens/login_staff_screen.dart';
import 'screens/login_student_screen.dart';
import 'screens/login_username_screen.dart';
import 'screens/student_tutors_screen.dart';
import 'screens/users_list_screen.dart';
import 'state/session.dart';

// Pantallas a las que se puede entrar sin haber iniciado sesión.
const _publicRoutes = {
  '/login',
  '/login/staff',
  '/login/username',
  '/login/pictograms',
};

GoRouter buildRouter(Session session) {
  return GoRouter(
    initialLocation: '/login',
    refreshListenable: session,
    redirect: (context, state) {
      final isPublic = _publicRoutes.contains(state.matchedLocation);
      if (!session.loggedIn && !isPublic) return '/login';
      if (session.loggedIn && isPublic) {
        return session.isStaff ? '/admin' : '/activities';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (_, __) => const LoginStudentScreen(),
        routes: [
          GoRoute(
            path: 'staff',
            builder: (_, __) => const LoginStaffScreen(),
          ),
          GoRoute(
            path: 'username',
            builder: (_, __) => const LoginUsernameScreen(),
          ),
          GoRoute(
            path: 'pictograms',
            builder: (_, __) => const LoginPictogramsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/activities',
        builder: (_, __) => const ActivitiesScreen(),
      ),
      GoRoute(
        path: '/admin',
        builder: (_, __) => const UsersListScreen(),
        routes: [
          GoRoute(
            path: 'users/:id/activities',
            builder: (_, state) =>
                ActivitiesScreen(studentName: state.extra as String?),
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
          // TODO: users/new (HU-38), users/:id/edit (HU-40)
        ],
      ),
    ],
  );
}