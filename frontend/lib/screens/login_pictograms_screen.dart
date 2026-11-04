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

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class _Picto {
  final String label;
  final IconData icon;
  const _Picto(this.label, this.icon);
}

class LoginPictogramsScreen extends StatefulWidget {
  const LoginPictogramsScreen({super.key});

  @override
  State<LoginPictogramsScreen> createState() => _LoginPictogramsScreenState();
}

class _LoginPictogramsScreenState extends State<LoginPictogramsScreen> {
  static const _length = 3;

  // TODO: sustituir por los pictogramas reales.
  static const _pictos = [
    _Picto('Sol', Icons.wb_sunny),
    _Picto('Luna', Icons.nightlight),
    _Picto('Estrella', Icons.star),
    _Picto('Corazón', Icons.favorite),
    _Picto('Flor', Icons.local_florist),
    _Picto('Casa', Icons.home),
    _Picto('Pelota', Icons.sports_soccer),
    _Picto('Coche', Icons.directions_car),
    _Picto('Gato', Icons.pets),
  ];

  int _step = 0; // 0 = usuario, 1 = contraseña
  final List<List<int>> _chosen = [[], []];

  List<int> get _current => _chosen[_step];

  void _add(int index) {
    if (_current.length >= _length) return;
    setState(() => _current.add(index));
  }

  void _removeLast() {
    if (_current.isEmpty) return;
    setState(() => _current.removeLast());
  }

  void _back() {
    if (_step == 1) {
      setState(() => _step = 0);
    } else {
      context.go('/login');
    }
  }

  void _next() {
    if (_step == 0) {
      setState(() => _step = 1);
    } else {
      // TODO: iniciar sesión del alumno con la API.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final full = _current.length == _length;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back),
          onPressed: _back,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      _step == 0
                          ? 'Elige los pictogramas de tu usuario'
                          : 'Ahora elige los de tu contraseña',
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _length; i++) ...[
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer.withAlpha(140),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: i < _current.length
                              ? Icon(
                            _pictos[_current[i]].icon,
                            size: 48,
                            color: scheme.primary,
                          )
                              : null,
                        ),
                        const SizedBox(width: 12),
                      ],
                      IconButton.filledTonal(
                        tooltip: 'Borrar el último pictograma',
                        iconSize: 32,
                        constraints:
                        const BoxConstraints(minWidth: 64, minHeight: 64),
                        onPressed: _removeLast,
                        icon: const Icon(Icons.backspace),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    alignment: WrapAlignment.center,
                    children: [
                      for (var i = 0; i < _pictos.length; i++)
                        Semantics(
                          button: true,
                          label: _pictos[i].label,
                          excludeSemantics: true,
                          child: Material(
                            color: scheme.primaryContainer.withAlpha(110),
                            borderRadius: BorderRadius.circular(20),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => _add(i),
                              child: SizedBox(
                                width: 120,
                                height: 120,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      _pictos[i].icon,
                                      size: 48,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      _pictos[i].label,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  FilledButton(
                    onPressed: full ? _next : null,
                    child: Text(_step == 0 ? 'Siguiente' : 'Entrar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}