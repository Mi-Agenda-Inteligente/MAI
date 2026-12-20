// ╔══════════════════════════════════════════════════════════════════╗
// ║                                                                  ║
// ║               P R O V I S I O N A L                              ║
// ║                                                                  ║
// ║   Esta pantalla NO está prototipada ni diseñada.                 ║
// ║   Es solo un marcador de sitio para que el router tenga          ║
// ║   un destino válido cuando entra un tutor (profesor/familiar).   ║
// ║                                                                  ║
// ║   TODO: sustituir por el diseño real cuando el grupo lo defina   ║
// ║         y la API tenga un endpoint de "mis alumnos".             ║
// ║                                                                  ║
// ╚══════════════════════════════════════════════════════════════════╝

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_client.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';
import '../widgets/login_pictos.dart';

// Login del alumno con pictogramas. La idea: cada pictograma equivale a una
// palabra, y el pictograma elegido se traduce a texto para formar el nombre
// de usuario (paso 1) y la contraseña (paso 2) con los que se inicia sesión.
// Hay UN solo pictograma por paso, y el de la contraseña tiene que ser el
// mismo que el del usuario: en el paso 2 el resto salen en gris y no se
// pueden pulsar, así que el alumno nunca se equivoca.
// Al pulsar "Entrar" llama a Session.login con esos dos textos (el mismo
// POST /auth/login de siempre). Si entra, el router lleva al alumno a su
// agenda. La cuenta tiene que existir con ese usuario y esa contraseña.
//
// La pantalla NO tiene scroll (está pensada para tablets): el teclado de
// pictogramas ocupa todo el hueco que queda entre el título y el botón, y
// los pictogramas se reparten en páginas.
//
// La lista de pictogramas, la longitud, el separador y el teclado están en
// widgets/login_pictos.dart, porque la creación de cuentas del profesor usa
// exactamente los mismos.

/// Pantalla de acceso con pictogramas para alumnos: eligen un pictograma para usuario y contraseña.
class LoginPictogramsScreen extends StatefulWidget {
  /// Crea la pantalla de login con pictogramas.
  const LoginPictogramsScreen({super.key});

  @override
  State<LoginPictogramsScreen> createState() => _LoginPictogramsScreenState();
}

class _LoginPictogramsScreenState extends State<LoginPictogramsScreen> {
  // region Estado

  int _step = 0; // 0 = usuario, 1 = contraseña

  // Posiciones elegidas en cada paso (índices de loginPictos).
  final List<List<int>> _chosen = [[], []];

  // Pictogramas elegidos en el paso actual.
  List<int> get _current => _chosen[_step];

  // Mientras se inicia sesión, se bloquean los botones y sale una ruedecita.
  bool _loading = false;

  // Mensaje de error al iniciar sesión (null = sin error).
  String? _error;

  // endregion

  // region Enlaces del crédito

  // Toques sobre "ARASAAC" y "CC BY-NC-SA" del crédito. Un TextSpan necesita
  // su propio reconocedor, y hay que liberarlo en dispose().
  late final TapGestureRecognizer _arasaacTap = TapGestureRecognizer()
    ..onTap = () => _open('https://arasaac.org');
  late final TapGestureRecognizer _licenseTap = TapGestureRecognizer()
    ..onTap = () =>
        _open('https://creativecommons.org/licenses/by-nc-sa/4.0/deed.es');

  @override
  void dispose() {
    _arasaacTap.dispose();
    _licenseTap.dispose();
    super.dispose();
  }

  // Abre un enlace en el navegador. Si no se puede, avisa.
  Future<void> _open(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('No se ha podido abrir el enlace.')),
        );
    }
  }

  // endregion

  // region Acciones

  // El teclado avisa con la nueva lista cada vez que se añade o se borra uno.
  void _onChanged(List<int> list) {
    setState(() {
      _error = null;
      _chosen[_step] = list;
    });
  }

  void _back() {
    if (_loading) return;
    if (_step == 1) {
      setState(() {
        _error = null;
        // Se borra la contraseña: si el alumno cambia de pictograma de
        // usuario, no puede quedarse con la contraseña anterior.
        _chosen[1] = [];
        _step = 0;
      });
    } else {
      context.go('/login');
    }
  }

  // Paso 1 -> pasa a la contraseña. Paso 2 -> inicia sesión.
  Future<void> _next() async {
    if (_step == 0) {
      setState(() => _step = 1);
      return;
    }

    // Se guarda la sesión antes del await para no usar el context después.
    final session = context.read<Session>();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Si entra, la sesión avisa al router y este cambia de pantalla.
      await session.login(loginTextOf(_chosen[0]), loginTextOf(_chosen[1]));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final full = _current.length == loginPictoLength;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: _loading ? null : _back),
      ),
      body: SafeArea(
        // Align (y no Center) para que la columna pueda ocupar todo el alto.
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Column(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      _step == 0
                          ? 'Elige tu pictograma'
                          : 'Ahora pulsa el mismo pictograma',
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Casilla, borrar y teclado. Ocupa todo el hueco que queda
                  // y se adapta a él, sin scroll. La traducción a texto solo
                  // se enseña en el paso 1: la contraseña no se enseña.
                  Expanded(
                    child: PictoSequencePicker(
                      value: _current,
                      onChanged: _onChanged,
                      enabled: !_loading,
                      textLabel: _step == 0 ? 'Usuario' : null,
                      // Paso 2: solo queda activo el pictograma elegido como
                      // usuario; el resto salen en gris.
                      onlyIndex: _step == 1 && _chosen[0].isNotEmpty
                          ? _chosen[0].first
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_error != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton(
                    onPressed: (full && !_loading) ? _next : null,
                    child: _loading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_step == 0 ? 'Siguiente' : 'Entrar'),
                  ),
                  const SizedBox(height: 8),

                  // Crédito obligatorio de los pictogramas (licencia
                  // CC BY-NC-SA): hay que citar la autoría y la licencia.
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text.rich(
                      TextSpan(
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        children: [
                          const TextSpan(text: 'Pictogramas: Sergio Palao / '),
                          // Enlace a la web de ARASAAC.
                          TextSpan(
                            text: 'ARASAAC',
                            recognizer: _arasaacTap,
                            style: TextStyle(
                              color: scheme.primary,
                              decoration: TextDecoration.underline,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const TextSpan(text: ' (Gobierno de Aragón) · '),
                          // Enlace al texto de la licencia.
                          TextSpan(
                            text: 'CC BY-NC-SA',
                            recognizer: _licenseTap,
                            style: TextStyle(
                              color: scheme.primary,
                              decoration: TextDecoration.underline,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // endregion
}
