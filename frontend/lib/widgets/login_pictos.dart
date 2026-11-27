import 'package:flutter/material.dart';

// Pictogramas del login del alumno y selector para elegirlos.
// Lo usan dos pantallas, para que SIEMPRE traduzcan igual:
//  - el login del alumno (entra eligiendo los pictogramas);
//  - la creación de cuentas del profesor (crea la cuenta con ellos).
// Si cambia la lista, la longitud o el separador, solo hay que tocar aquí.

// region Configuración

// Cuántos pictogramas hay que elegir en cada paso (usuario o contraseña).
const loginPictoLength = 3;

// Con qué se unen las palabras al traducir la secuencia a texto
// ("sol-luna-casa"). Está por confirmar con el equipo.
const loginPictoSeparator = '-';

// Un pictograma: lo que se ve, lo que se lee en voz alta y su traducción.
class LoginPicto {
  // Nombre que se muestra en pantalla y que leen los lectores de pantalla.
  final String label;

  // Traducción literal a texto (minúsculas y sin tildes). Es lo que se
  // usa para formar el usuario y la contraseña.
  final String text;

  // Id del pictograma en ARASAAC.
  final int id;

  const LoginPicto(this.label, this.text, this.id);

  String get url => 'https://api.arasaac.org/v1/pictograms/$id?download=false';
}

// TODO: sustituir por los pictogramas reales.
const loginPictos = [
  LoginPicto('Sol', 'sol', 7252),
  LoginPicto('Luna', 'luna', 2933),
  LoginPicto('Estrella', 'estrella', 2752),
  LoginPicto('Corazón', 'corazon', 4613),
  LoginPicto('Flor', 'flor', 7104),
  LoginPicto('Casa', 'casa', 6964),
  LoginPicto('Pelota', 'pelota', 3241),
  LoginPicto('Coche', 'coche', 2339),
  LoginPicto('Gato', 'gato', 7114),
];

// Convierte una secuencia de posiciones de `loginPictos` en su texto.
// Ejemplo: [Sol, Luna, Casa] -> "sol-luna-casa".
String loginTextOf(List<int> indexes) {
  return indexes.map((i) => loginPictos[i].text).join(loginPictoSeparator);
}

// endregion

// region Imagen

// Dibuja el pictograma de ARASAAC. Si tarda en cargar muestra una ruedecita
// y si falla (sin internet, CORS...) un icono de "no disponible".
class LoginPictoImage extends StatelessWidget {
  final LoginPicto picto;

  // Lado del cuadrado donde se dibuja (ancho = alto).
  final double size;

  const LoginPictoImage(this.picto, {super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    // Color principal del tema; solo se usa para el icono de error.
    final color = Theme.of(context).colorScheme.primary;

    return Image.network(
      picto.url,
      width: size,
      height: size,
      // Encoge la imagen para que quepa entera, sin deformarla ni recortarla.
      fit: BoxFit.contain,
      // Texto que leen los lectores de pantalla.
      semanticLabel: picto.label,
      loadingBuilder: (context, child, progress) {
        // progress == null significa que ya ha cargado: se muestra la imagen.
        if (progress == null) return child;
        // Si no, una ruedecita en un cuadrado del mismo tamaño, para que la
        // pantalla no "salte" al terminar de cargar.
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
      errorBuilder: (context, error, stackTrace) =>
          Icon(Icons.image_not_supported, size: size, color: color),
    );
  }
}

// endregion

// region Selector

// Filtro que pasa los colores a grises. Se usa en los pictogramas que el
// niño ya no puede elegir.
final _grayscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0, //
]);

// Casillas con lo elegido, botón de borrar el último y cuadrícula con todos
// los pictogramas. No guarda estado: la pantalla le pasa la lista elegida
// (`value`, posiciones de `loginPictos`) y recibe la nueva en `onChanged`.
class PictoSequencePicker extends StatelessWidget {
  // Posiciones elegidas hasta ahora (máximo `loginPictoLength`).
  final List<int> value;
  final ValueChanged<List<int>> onChanged;

  // false = botones bloqueados (por ejemplo, mientras se envía).
  final bool enabled;

  // Si no es null, debajo de las casillas se enseña la traducción a texto:
  // "Usuario: sol-luna-casa".
  final String? textLabel;

  // true = centrado (login del alumno); false = a la izquierda (menús de
  // tutor y administración).
  final bool centered;

  const PictoSequencePicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.textLabel,
    this.centered = true,
  });

  // Regla: un usuario (o contraseña) lleva UN solo pictograma repetido
  // ("sol-sol-sol"). Cuando ya hay uno elegido, solo se puede volver a
  // pulsar ese; el resto se ponen en gris. Al borrar hasta quedar vacío,
  // se puede elegir cualquiera otra vez. Con todas las casillas llenas ya
  // no se puede elegir ninguno.
  bool _isAllowed(int index) {
    if (!enabled || value.length >= loginPictoLength) return false;
    return value.isEmpty || value.first == index;
  }

  void _add(int index) {
    if (!_isAllowed(index)) return;
    onChanged([...value, index]);
  }

  void _removeLast() {
    if (!enabled || value.isEmpty) return;
    onChanged(value.sublist(0, value.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final align = centered ? MainAxisAlignment.center : MainAxisAlignment.start;

    return Column(
      crossAxisAlignment:
      centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: align,
          children: [
            for (var i = 0; i < loginPictoLength; i++) ...[
              _buildSlot(context, i),
              const SizedBox(width: 12),
            ],
            IconButton.filledTonal(
              tooltip: 'Borrar el último pictograma',
              iconSize: 32,
              constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
              onPressed: enabled ? _removeLast : null,
              icon: const Icon(Icons.backspace),
            ),
          ],
        ),

        // Traducción a texto de lo elegido.
        if (textLabel != null && value.isNotEmpty) ...[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(
              '$textLabel: ${loginTextOf(value)}',
              style: theme.textTheme.titleMedium,
              textAlign: centered ? TextAlign.center : TextAlign.start,
            ),
          ),
        ],
        const SizedBox(height: 32),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          children: [
            for (var i = 0; i < loginPictos.length; i++)
              _buildPictoButton(context, i, scheme),
          ],
        ),
      ],
    );
  }

  // Casilla donde se ve el pictograma elegido en la posición `i` (con su
  // nombre debajo) o un hueco vacío.
  Widget _buildSlot(BuildContext context, int i) {
    final scheme = Theme.of(context).colorScheme;
    final picto = i < value.length ? loginPictos[value[i]] : null;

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
                LoginPictoImage(picto, size: 36),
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
  Widget _buildPictoButton(BuildContext context, int i, ColorScheme scheme) {
    final picto = loginPictos[i];
    final allowed = _isAllowed(i);

    final button = Semantics(
      button: true,
      // Los lectores de pantalla avisan de que no se puede pulsar.
      enabled: allowed,
      label: picto.label,
      excludeSemantics: true,
      child: Material(
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: allowed ? () => _add(i) : null,
          child: SizedBox(
            width: 120,
            height: 120,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                LoginPictoImage(picto, size: 48),
                const SizedBox(height: 8),
                Text(
                  picto.label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (allowed) return button;

    // Pictograma bloqueado: en gris y más apagado.
    return ColorFiltered(
      colorFilter: _grayscale,
      child: Opacity(opacity: 0.45, child: button),
    );
  }
}

// endregion