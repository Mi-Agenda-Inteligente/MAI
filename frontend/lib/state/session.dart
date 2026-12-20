import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../models/accessibility_personalization_options.dart';
import '../models/app_user.dart';

/// Guarda quién ha iniciado sesión y avisa a la app cuando cambia.
/// El router la vigila: al cambiar, redirige a la pantalla que toque.
class Session extends ChangeNotifier {
  /// Cliente API compartido por la sesión.
  final ApiClient api;
  /// Crea la sesión usando el cliente API indicado.
  Session(this.api);

  // region Estado

  // Usuario que ha entrado (null si no hay sesión).
  AppUser? _user;

  // Opciones de personalización del usuario que ha entrado (solo los alumnos
  // las tienen; para el personal, vacío).
  Map<String, dynamic> _personalization = const {};

  // El alumno tiene la independencia en "Capaz". Se lee al entrar. Solo
  // entonces la API le deja crear y descartar sus propias actividades.
  bool _capable = false;

  // El alumno tiene activada la opción de accesibilidad "menos_estimulos".
  bool _lessStimuli = false;

  // El alumno tiene activada la opción de accesibilidad "contraste_alto".
  bool _highContrast = false;

  // Si se muestran pictogramas y/o texto al alumno.
  bool _showPictograms = true;
  bool _showText = true;

  /// Hay sesión iniciada.
  bool get loggedIn => _user != null;

  /// El alumno ha elegido letra grande (false para el resto de usuarios).
  bool get largeText => _personalization[largeTextKey] == true;

  /// El alumno tiene activados los recordatorios / pantalla de inicio.
  bool get reminders => (_personalization[remindersKey] as bool?) ?? true;

  /// Id del tema de color del alumno (null si no tiene o no ha entrado nadie).
  String? get themeId => _personalization[themeKey] as String?;

  /// El alumno es "Capaz" (independencia). Si no tiene la opción elegida o es
  /// "No capaz", es false.
  bool get isCapable => _capable;

  /// El alumno tiene activado "menos_estimulos".
  bool get lessStimuli => _lessStimuli;

  /// El alumno tiene activado "contraste_alto".
  bool get highContrast => _highContrast;

  /// Si se deben mostrar pictogramas.
  bool get showPictograms => _showPictograms;

  /// Si se debe mostrar texto.
  bool get showText => _showText;

  /// Es administradora.
  bool get isAdmin => _user?.role == UserRole.admin;

  /// Es tutor (profesor o familiar).
  bool get isTutor => _user?.role.isTutor ?? false;

  /// Es profesor (un tutor que no es familiar). Puede crear cuentas de alumnos.
  bool get isTeacher => _user?.role == UserRole.teacher;

  /// Es personal (administradora o tutor): usa el menú de lista a la izquierda.
  bool get isStaff => isAdmin || isTutor;

  /// Nombre para mostrar en pantalla (la API solo tiene "username").
  String get displayName => _user?.username ?? '';

  /// Usuario completo, por si una pantalla necesita su id o su rol.
  AppUser? get user => _user;

  // endregion

  // region Iniciar sesión

  /// Login de personal (HU-57) y, más adelante, también del alumno.
  /// Lanza ApiException con un mensaje amable si algo falla.
  Future<void> login(String username, String password) async {
    // 1. Pide el token (la API lo guarda dentro de ApiClient).
    await api.login(username, password);

    try {
      // 2. Pregunta quién es: devuelve id, username e isAdmin.
      final me = await api.me();

      // 3. Pide sus datos completos para conocer el rol real.
      final data = await api.getUser(me['id'] as String);
      _user = AppUser.fromJson(data);
      _personalization = personalizationFromApi(data);

      // 4. Opciones de accesibilidad: independencia, menos estímulos,
      // contraste alto, pictogramas y texto.
      final accessibility = data['opciones_accesibilidad'];
      final parsedAccessibility = accessibilityFromApi(
        accessibility is Map<String, dynamic> ? accessibility : null,
      );
      _capable = parsedAccessibility['independencia'] == AccessibilityValue.yes;
      _lessStimuli =
          parsedAccessibility['menos_estimulos'] == AccessibilityValue.yes;
      _highContrast =
          parsedAccessibility['contraste_alto'] == AccessibilityValue.yes;

      if (_user?.role == UserRole.student) {
        final hasPictos =
            parsedAccessibility['alumno_pictogramas'] != AccessibilityValue.no;
        _showPictograms = hasPictos;
        _showText = true;
      } else {
        _showPictograms = true;
        _showText = true;
      }

      // Avisa al router para que redirija.
      notifyListeners();
    } catch (_) {
      // Si falla a mitad, no dejamos un token suelto sin usuario.
      api.clearToken();
      rethrow;
    }
  }

  // endregion

  // region Personalización

  /// Actualiza las opciones de personalización del alumno que ha entrado (por
  /// ejemplo, tras guardarlas en la pestaña "Ajustes") y avisa a la app para
  /// que las aplique al momento (tema, tamaño de letra, recordatorios...).
  void updatePersonalization(Map<String, dynamic> values) {
    _personalization = {..._personalization, ...values};
    notifyListeners();
  }

  // endregion

  // region Cerrar sesión

  /// Avisa a la API, borra el token y limpia el usuario.
  Future<void> logout() async {
    await api.logout();
    _user = null;
    _personalization = const {};
    _capable = false;
    _lessStimuli = false;
    _highContrast = false;
    _showPictograms = true;
    _showText = true;
    notifyListeners();
  }

  // endregion
}
