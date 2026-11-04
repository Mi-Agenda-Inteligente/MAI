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
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../state/session.dart';

// Login del alumno con pictogramas. La idea: cada pictograma equivale a una
// palabra, y la secuencia elegida se traduce a texto para formar el nombre de
// usuario (paso 1) y la contraseña (paso 2) con los que se inicia sesión.
// Al pulsar "Entrar" llama a Session.login con esos dos textos (el mismo
// POST /auth/login de siempre). Si entra, el router lleva al alumno a su
// agenda. La cuenta tiene que existir con ese usuario y esa contraseña.

// region Pictogramas

// Un pictograma: lo que se ve, lo que se lee en voz alta y su traducción.
class _Picto {
  // Nombre que se muestra en pantalla y que leen los lectores de pantalla.
  final String label;

  // Traducción literal a texto (minúsculas y sin tildes). Es lo que se
  // usará para formar el usuario y la contraseña.
  final String text;

  //Id que hace referencia a un pictograma en su JSON
  // Picto provisional (la API no tiene endpoint de pictogramas).
  final int id;
  //Cambiamos picto por el id
  const _Picto(this.label, this.text, this.id);
  //Llamada a la API que sustituira el id , por el id correspondiente según el símbolo
  String get url => 'https://api.arasaac.org/v1/pictograms/$id?download=false';
}


// Dibuja el pictograma de ARASAAC. Si tarda en cargar muestra una ruedecita
// y si falla (sin internet, CORS...) un icono de "no disponible".
//Formada por un objeto picto con sus elementos y un tamanio para poder directamente poner en la representación
class _PictoImage extends StatelessWidget {
  // Qué pictograma hay que dibujar.
  final _Picto picto;

  // Lado del cuadrado donde se dibuja (ancho = alto).
  final double size;

  const _PictoImage(this.picto, {required this.size});

  @override
  Widget build(BuildContext context) {
    // Color principal del tema; solo se usa para el icono de error.
    final color = Theme.of(context).colorScheme.primary;

    // Descarga la imagen de internet usando la dirección del pictograma.
    return Image.network(
      picto.url,
      width: size,
      height: size,
      // Encoge la imagen para que quepa entera, sin deformarla ni recortarla.
      fit: BoxFit.contain,
      // Texto que leen los lectores de pantalla.
      semanticLabel: picto.label,
      // Se ejecuta mientras la imagen se descarga.
      loadingBuilder: (context, child, progress) {
        // progress == null significa que ya ha cargado: se muestra la imagen.
        if (progress == null) return child;
        // Si no, se muestra una ruedecita en un cuadrado del mismo tamaño,
        // para que la pantalla no "salte" al terminar de cargar.
        return SizedBox(
          width: size,
          height: size,
          child: Center(
            child: SizedBox(
              width: size / 2,
              height: size / 2,
              child: const CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      },
      // Se ejecuta solo si falla la descarga (sin internet, URL mala, CORS...).
      errorBuilder: (context, error, stackTrace) =>
          Icon(Icons.image_not_supported, size: size, color: color),
    );
  }
}

// endregion

class LoginPictogramsScreen extends StatefulWidget {
  const LoginPictogramsScreen({super.key});

  @override
  State<LoginPictogramsScreen> createState() => _LoginPictogramsScreenState();
}

class _LoginPictogramsScreenState extends State<LoginPictogramsScreen> {
  // region Configuración

  // Cuántos pictogramas hay que elegir en cada paso.
  static const _length = 3;

  // Con qué se unen las palabras al traducir la secuencia a texto
  // ("sol-luna-casa"). Está por confirmar con el equipo; si cambia, solo hay
  // que tocar esta línea.
  static const _separator = '-';

  // TODO: sustituir por los pictogramas reales.
  static const _pictos = [
    _Picto('Sol', 'sol', 7252),
    _Picto('Luna', 'luna', 2933),
    _Picto('Estrella', 'estrella', 2752),
    _Picto('Corazón', 'corazon', 4613),
    _Picto('Flor', 'flor', 7104),
    _Picto('Casa', 'casa', 6964),
    _Picto('Pelota', 'pelota', 3241),
    _Picto('Coche', 'coche', 2339),
    _Picto('Gato', 'gato', 7114),
  ];


  // endregion

  // region Estado

  int _step = 0; // 0 = usuario, 1 = contraseña

  // Posiciones elegidas en cada paso (índices de _pictos).
  final List<List<int>> _chosen = [[], []];

  // Pictogramas elegidos en el paso actual.
  List<int> get _current => _chosen[_step];

  // Mientras se inicia sesión, se bloquean los botones y sale una ruedecita.
  bool _loading = false;

  // Mensaje de error al iniciar sesión (null = sin error).
  String? _error;

  // endregion

  // region Traducción a texto

  // Convierte una secuencia de pictogramas en su texto literal.
  // Ejemplo: [Sol, Luna, Casa] -> "sol-luna-casa".
  String _textOf(List<int> indexes) {
    return indexes.map((i) => _pictos[i].text).join(_separator);
  }

  // endregion

  // region Acciones

  void _add(int index) {
    if (_loading || _current.length >= _length) return;
    setState(() {
      _error = null;
      _current.add(index);
    });
  }

  void _removeLast() {
    if (_loading || _current.isEmpty) return;
    setState(() {
      _error = null;
      _current.removeLast();
    });
  }

  void _back() {
    if (_loading) return;
    if (_step == 1) {
      setState(() {
        _error = null;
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
      await session.login(_textOf(_chosen[0]), _textOf(_chosen[1]));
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
    final full = _current.length == _length;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back),
          onPressed: _loading ? null : _back,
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
                        _buildSlot(i),
                        const SizedBox(width: 12),
                      ],
                      IconButton.filledTonal(
                        tooltip: 'Borrar el último pictograma',
                        iconSize: 32,
                        constraints: const BoxConstraints(
                          minWidth: 64,
                          minHeight: 64,
                        ),
                        onPressed: _loading ? null : _removeLast,
                        icon: const Icon(Icons.backspace),
                      ),
                    ],
                  ),

                  // Traducción del usuario a texto (solo en el paso 1). La
                  // contraseña no se enseña.
                  if (_step == 0 && _current.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Usuario: ${_textOf(_chosen[0])}',
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    alignment: WrapAlignment.center,
                    children: [
                      for (var i = 0; i < _pictos.length; i++)
                        _buildPictoButton(i, theme, scheme),
                    ],
                  ),
                  const SizedBox(height: 32),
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
                    const SizedBox(height: 16),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Casilla donde se ve el pictograma elegido en la posición `i` (con su
  // nombre debajo) o un hueco vacío.
  Widget _buildSlot(int i) {
    final scheme = Theme.of(context).colorScheme;
    final picto = i < _current.length ? _pictos[_current[i]] : null;

    return Semantics(
      label: picto == null
          ? 'Pictograma ${i + 1}: vacío'
          : 'Pictograma ${i + 1}: ${picto.label}',
      excludeSemantics: true,
      child: Container(
        width: 80,
        height: 80,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withAlpha(140),
          borderRadius: BorderRadius.circular(20),
        ),
        child: picto == null
            ? null
        // FittedBox reduce el contenido si no cabe, en vez de desbordar.
            : FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PictoImage(picto, size: 36), //Cambiado por objeto picto image con tam 36
                Text(
                  picto.label,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Botón grande para elegir el pictograma `i` de la cuadrícula.
  Widget _buildPictoButton(int i, ThemeData theme, ColorScheme scheme) {
    return Semantics(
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
                _PictoImage(_pictos[i], size: 48), //Cambiamos por objeto picto con tam 48
                const SizedBox(height: 8),
                Text(_pictos[i].label, style: theme.textTheme.titleMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }

// endregion
}