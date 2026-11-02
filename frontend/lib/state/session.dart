import 'package:flutter/foundation.dart';
import '../api/api_client.dart';

class Session extends ChangeNotifier {
  final ApiClient api;
  Session(this.api);

  bool _loggedIn = false;
  bool _isStaff = false;
  bool _isAdmin = false;
  int? _userId;
  String? _displayName;

  bool get loggedIn => _loggedIn;

  /// Tutor o administradora (todo el que no es alumno).
  bool get isStaff => _isStaff;

  /// Solo la administradora.
  bool get isAdmin => _isAdmin;

  /// Id del usuario que ha entrado (null si aún no se conoce).
  int? get userId => _userId;

  String get displayName => _displayName ?? '';

  /// Tutor o administradora (HU-57).
  Future<void> loginStaff(String username, String password) async {
    final data = await api.login(username, password);
    _loggedIn = true;
    _isStaff = true;

    // TODO: confirmar con la API el nombre real del campo `role` y sus
    // valores. Mientras no venga en la respuesta, se trata como
    // administradora para poder probar con admin / 123456.
    final role = (data['role'] as String?)?.toLowerCase();
    _isAdmin = role == null ||
        role == 'admin' ||
        role == 'administrator' ||
        role == 'administradora';

    // TODO: confirmar el nombre real del campo del id en la API.
    _userId = data['id'] as int?;
    _displayName = data['name'] as String? ?? username;
    notifyListeners();
  }

  /// Alumno (HU-58). TODO: sustituir por llamada real a la API
  /// cuando se decida cómo entra el alumno (sin clave, PIN, pictograma...).
  void enterAsStudent(String name) {
    _loggedIn = true;
    _isStaff = false;
    _isAdmin = false;
    _userId = null;
    _displayName = name;
    notifyListeners();
  }

  /// ¿Puede esta persona gestionar los tutores de ese alumno (HU-43)?
  /// La administradora siempre; un tutor, solo si está asociado al alumno.
  bool canManageTutorsOf(int studentId) {
    if (_isAdmin) return true;
    if (!_isStaff) return false;
    // TODO: comprobar con la API que este tutor está asociado al alumno.
    // Provisional: se permite a cualquier tutor para poder probar la UI.
    return true;
  }

  void logout() {
    api.clearToken();
    _loggedIn = false;
    _isStaff = false;
    _isAdmin = false;
    _userId = null;
    _displayName = null;
    notifyListeners();
  }
}