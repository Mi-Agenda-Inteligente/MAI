import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../utils/picto_tts.dart';

// Pictogramas del login del alumno y selector para elegirlos.
// Lo usan dos pantallas, para que SIEMPRE traduzcan igual:
//  - el login del alumno (entra eligiendo el pictograma);
//  - la creación de cuentas del profesor (crea la cuenta con él).
// Si cambia la lista, la longitud o el separador, solo hay que tocar aquí.
//
// Hay 298 pictogramas repartidos en 11 categorías (las páginas de cada una
// dependen del tamaño de la pantalla). Cada alumno tiene UNO,
// que le sirve de usuario y de contraseña. Su "texto" (el que se manda a la
// API) sale de la etiqueta sin tildes y en minúsculas ("Pingüino" ->
// "pinguino"). OJO: ese texto ES el usuario de la cuenta, así que si se
// cambia una etiqueta, las cuentas que ya usan ese pictograma dejan de entrar.
//
// Las imágenes son de ARASAAC (https://arasaac.org). Los IDs no están
// escritos a mano: se buscan en la API por palabra y se guardan en memoria
// (ver ArasaacIds). Si alguna palabra sale con un dibujo que no te gusta,
// fija su ID a mano: _p('Rosa', id: 1234).
//
// Los pictos de las categorías (la fila de arriba del teclado) NO se piden a
// la API: están descargados en assets/pictos/ para que salgan al momento.

// region Configuración

/// Cuántos pictogramas hay que elegir en cada paso (usuario o contraseña).
const loginPictoLength = 1;

/// Con qué se unen las palabras al traducir la secuencia a texto. Con un solo
/// pictograma ya no se usa, pero se deja por si vuelve a haber más de uno.
const loginPictoSeparator = '-';

/// Un pictograma: lo que se ve, lo que se lee en voz alta y su traducción.
class LoginPicto {
  /// Nombre que se muestra en pantalla y que leen los lectores de pantalla.
  final String label;

  /// Traducción literal a texto (minúsculas y sin tildes). Es lo que se
  /// usa para formar el usuario y la contraseña.
  final String text;

  /// Id del pictograma en ARASAAC. Si es null, se busca en la API con
  /// `keyword`. Se rellena a mano solo para fijar un dibujo concreto.
  final int? id;

  /// Palabra con la que se busca en ARASAAC. Si es null, la etiqueta.
  final String? search;

  /// Crea un pictograma de login con su etiqueta y texto.
  const LoginPicto(this.label, this.text, {this.id, this.search});

  /// Palabra clave usada para buscar el pictograma en ARASAAC.
  String get keyword => search ?? label.toLowerCase();

  /// URL de la imagen del pictograma para un id de ARASAAC.
  static String urlFor(int id) =>
      'https://api.arasaac.org/v1/pictograms/$id?download=false';
}

/// Una categoría de pictogramas: su nombre, su picto y sus pictogramas.
class LoginCategory {
  /// Nombre visible de la categoría.
  final String name;

  /// Icono de reserva, por si no hay imagen o no carga.
  final IconData icon;

  /// Nombre del archivo dentro de assets/pictos/.
  final String? image;

  /// Pictogramas que componen la categoría.
  final List<LoginPicto> pictos;

  /// Crea una categoría con su nombre, icono y pictogramas.
  const LoginCategory(this.name, this.icon, this.pictos, {this.image});
}

// Quita tildes y espacios: "Pingüino" -> "pinguino", "Oso" -> "oso".
String _toText(String label) {
  const from = 'áéíóúüñ';
  const to = 'aeiouun';
  var out = label.toLowerCase();
  for (var i = 0; i < from.length; i++) {
    out = out.replaceAll(from[i], to[i]);
  }
  return out.replaceAll(' ', '');
}

// Atajo para crear un pictograma a partir de su etiqueta.
LoginPicto _p(String label, {int? id, String? search}) =>
    LoginPicto(label, _toText(label), id: id, search: search);

/// Las categorías, en el orden en que salen en pantalla.
/// No puede haber dos pictogramas con la misma etiqueta (repetirían usuario).
final List<LoginCategory> loginCategories = [
  LoginCategory('Animales', Icons.pets, image: 'huella.png', [
    _p('Perro'),
    _p('Gato', id: 7114),
    _p('Conejo'),
    _p('Pájaro'),
    _p('Pez'),
    _p('Caballo'),
    _p('Vaca'),
    _p('Cerdo'),
    _p('Oveja'),
    _p('Gallina'),
    _p('Pato'),
    _p('Rana'),
    _p('Tortuga'),
    _p('Elefante'),
    _p('León'),
    _p('Mono'),
    _p('Jirafa'),
    _p('Oso'),
    _p('Delfín'),
    _p('Ballena'),
    _p('Mariposa'),
    _p('Abeja'),
    _p('Mariquita'),
    _p('Caracol'),
    _p('Pingüino'),
    _p('Cebra'),
    _p('Loro'),
  ]),
  LoginCategory('Comida', Icons.restaurant, image: 'cubiertos.png', [
    _p('Manzana'),
    _p('Plátano'),
    _p('Naranja'),
    _p('Fresa'),
    _p('Uva'),
    _p('Pera'),
    _p('Sandía'),
    _p('Limón'),
    _p('Cereza'),
    _p('Melón'),
    _p('Piña'),
    _p('Tomate'),
    _p('Zanahoria'),
    _p('Patata'),
    _p('Lechuga'),
    _p('Maíz'),
    _p('Pan'),
    _p('Queso'),
    _p('Huevo'),
    _p('Leche'),
    _p('Galleta'),
    _p('Helado'),
    _p('Tarta'),
    _p('Chocolate'),
    _p('Pizza'),
    _p('Pasta'),
    _p('Arroz'),
  ]),
  LoginCategory('Juegos', Icons.toys, image: 'parchis.png', [
    _p('Pelota', id: 3241),
    _p('Muñeca'),
    _p('Peluche'),
    _p('Globo'),
    _p('Cometa'),
    _p('Puzle'),
    _p('Bloques'),
    _p('Tambor'),
    _p('Guitarra'),
    _p('Piano'),
    _p('Trompeta'),
    _p('Flauta'),
    _p('Bicicleta'),
    _p('Patinete'),
    _p('Columpio'),
    _p('Tobogán'),
    _p('Dados'),
    _p('Cartas'),
    _p('Robot'),
    _p('Payaso'),
    _p('Castillo'),
    _p('Cubo'),
    _p('Pala'),
    _p('Regalo'),
    _p('Fiesta'),
    _p('Piscina'),
    _p('Parque'),
  ]),
  LoginCategory('Transporte', Icons.directions_car, [
    _p('Coche', id: 2339),
    _p('Autobús'),
    _p('Tren'),
    _p('Avión'),
    _p('Barco'),
    _p('Moto'),
    _p('Camión'),
    _p('Helicóptero'),
    _p('Ambulancia'),
    _p('Taxi'),
    _p('Tractor'),
    _p('Cohete'),
    _p('Submarino'),
    _p('Metro'),
    _p('Tranvía'),
    _p('Barca'),
    _p('Velero'),
    _p('Semáforo'),
    _p('Carretera'),
    _p('Puente'),
    _p('Gasolinera'),
    _p('Aeropuerto'),
    _p('Estación'),
    _p('Puerto'),
    _p('Casco'),
    _p('Grúa'),
    _p('Excavadora'),
  ]),
  LoginCategory('Casa', Icons.home, image: 'casa.png', [
    _p('Casa', id: 6964),
    _p('Puerta'),
    _p('Ventana'),
    _p('Cama'),
    _p('Sofá'),
    _p('Mesa'),
    _p('Silla'),
    _p('Lámpara'),
    _p('Televisión'),
    _p('Nevera'),
    _p('Horno'),
    _p('Lavadora'),
    _p('Bañera'),
    _p('Ducha'),
    _p('Váter'),
    _p('Lavabo'),
    _p('Espejo'),
    _p('Reloj'),
    _p('Llave'),
    _p('Cortina'),
    _p('Alfombra'),
    _p('Almohada'),
    _p('Manta'),
    _p('Escalera'),
    _p('Armario'),
    _p('Plato'),
    _p('Vaso'),
  ]),
  LoginCategory('Ropa', Icons.checkroom, image: 'percha.png', [
    _p('Camiseta'),
    _p('Pantalón'),
    _p('Falda'),
    _p('Vestido'),
    _p('Jersey'),
    _p('Chaqueta'),
    _p('Abrigo'),
    _p('Calcetines'),
    _p('Zapatos'),
    _p('Zapatillas'),
    _p('Botas'),
    _p('Gorra'),
    _p('Sombrero'),
    _p('Gorro'),
    _p('Bufanda'),
    _p('Guantes'),
    _p('Pijama'),
    _p('Bañador'),
    _p('Paraguas'),
    _p('Gafas'),
    _p('Mochila'),
    _p('Bolso'),
    _p('Camisa'),
    _p('Cepillo', search: 'cepillo de dientes'),
    _p('Jabón'),
    _p('Toalla'),
    _p('Peine'),
  ]),
  LoginCategory('Naturaleza', Icons.park, image: 'pino.png', [
    _p('Sol', id: 7252),
    _p('Luna', id: 2933),
    _p('Estrella', id: 2752),
    _p('Nube'),
    _p('Lluvia'),
    _p('Nieve'),
    _p('Viento'),
    _p('Lago'),
    _p('Campo'),
    _p('Árbol'),
    _p('Flor', id: 7104),
    _p('Hoja'),
    _p('Montaña'),
    _p('Río'),
    _p('Mar'),
    _p('Playa'),
    _p('Isla'),
    _p('Volcán'),
    _p('Cueva'),
    _p('Bosque'),
    _p('Hierba'),
    _p('Piedra'),
    _p('Fuego'),
    _p('Agua'),
    _p('Cielo'),
    _p('Seta'),
    _p('Palmera'),
  ]),
  LoginCategory('Colores', Icons.palette, image: 'paleta.png', [
    _p('Rojo'),
    _p('Azul'),
    _p('Amarillo'),
    _p('Verde'),
    _p('Rosa'),
    _p('Morado'),
    _p('Marrón'),
    _p('Negro'),
    _p('Blanco'),
    _p('Gris'),
    _p('Círculo'),
    _p('Cuadrado'),
    _p('Triángulo'),
    _p('Rectángulo'),
    _p('Corazón', id: 4613),
    _p('Uno'),
    _p('Dos'),
    _p('Tres'),
    _p('Cuatro'),
    _p('Cinco'),
    _p('Seis'),
    _p('Siete'),
    _p('Ocho'),
    _p('Nueve'),
    _p('Diez'),
  ]),
  LoginCategory(
    'Cuerpo',
    Icons.emoji_emotions,
    image: 'persona_medio_cuerpo.png',
    [
      _p('Feliz'),
      _p('Triste'),
      _p('Enfadado'),
      _p('Sorprendido'),
      _p('Cansado'),
      _p('Enfermo'),
      _p('Tranquilo'),
      _p('Aburrido'),
      _p('Asustado'),
      _p('Cabeza'),
      _p('Pelo'),
      _p('Cara'),
      _p('Ojo'),
      _p('Nariz'),
      _p('Boca'),
      _p('Oreja'),
      _p('Diente'),
      _p('Lengua'),
      _p('Cuello'),
      _p('Brazo'),
      _p('Mano'),
      _p('Dedo'),
      _p('Barriga'),
      _p('Espalda'),
      _p('Pierna'),
      _p('Rodilla'),
      _p('Pie'),
    ],
  ),
  LoginCategory('Acciones', Icons.directions_run, image: 'correr.png', [
    _p('Comer'),
    _p('Beber'),
    _p('Dormir'),
    _p('Correr'),
    _p('Saltar'),
    _p('Jugar'),
    _p('Bailar'),
    _p('Cantar'),
    _p('Leer'),
    _p('Escribir'),
    _p('Dibujar'),
    _p('Bajar'),
    _p('Nadar'),
    _p('Andar'),
    _p('Abrazar'),
    _p('Reír'),
    _p('Llorar'),
    _p('Lavar'),
    _p('Cocinar'),
    _p('Ayudar'),
    _p('Compartir'),
    _p('Mirar'),
    _p('Escuchar'),
    _p('Hablar'),
    _p('Abrir'),
    _p('Cerrar'),
    _p('Subir'),
  ]),
  LoginCategory('Gente', Icons.school, image: 'adultos.png', [
    _p('Niño'),
    _p('Niña'),
    _p('Bebé'),
    _p('Mamá'),
    _p('Papá', search: 'padre'),
    _p('Abuelo'),
    _p('Abuela'),
    _p('Hermano'),
    _p('Hermana'),
    _p('Amigo'),
    _p('Profesor'),
    _p('Profesora'),
    _p('Médico'),
    _p('Policía'),
    _p('Bombero'),
    _p('Cocinero'),
    _p('Cartero'),
    _p('Escuela'),
    _p('Libro'),
    _p('Lápiz'),
    _p('Cuaderno'),
    _p('Tijeras'),
    _p('Pegamento'),
    _p('Goma'),
    _p('Regla'),
    _p('Ordenador'),
    _p('Tableta'),
    _p('Pizarra'),
    _p('Carpeta'),
    _p('Teléfono'),
  ]),
];

/// Todos los pictogramas en una sola lista. La selección se guarda como
/// posiciones de esta lista (igual que antes), así que el resto de pantallas
/// no cambia.
final List<LoginPicto> loginPictos = [
  for (final c in loginCategories) ...c.pictos,
];

/// Posición, en `loginPictos`, del primer pictograma de cada categoría.
final List<int> loginCategoryStarts = _computeCategoryStarts();

List<int> _computeCategoryStarts() {
  final starts = <int>[];
  var n = 0;
  for (final c in loginCategories) {
    starts.add(n);
    n += c.pictos.length;
  }
  return starts;
}

/// Categoría a la que pertenece una posición de `loginPictos`.
int loginCategoryOf(int index) {
  for (var c = loginCategories.length - 1; c >= 0; c--) {
    if (index >= loginCategoryStarts[c]) return c;
  }
  return 0;
}

/// Convierte una secuencia de posiciones de `loginPictos` en su texto.
/// Ejemplo: `[Perro]` -> "perro".
String loginTextOf(List<int> indexes) {
  return indexes.map((i) => loginPictos[i].text).join(loginPictoSeparator);
}

// endregion

// region Búsqueda de IDs en ARASAAC

/// Busca en ARASAAC el ID del pictograma de una palabra (el mejor resultado
/// de /bestsearch, en español) y lo guarda en memoria para no repetir la
/// petición. Hace como mucho 6 peticiones a la vez para no saturar la API.
class ArasaacIds {
  static final Map<String, Future<int?>> _cache = {};
  static const _maxParallel = 6;
  static int _running = 0;
  static final List<Completer<void>> _waiting = [];

  /// Busca y memoriza el id de ARASAAC del pictograma de una palabra.
  static Future<int?> of(String keyword) {
    final future = _cache.putIfAbsent(keyword, () => _fetch(keyword));
    // Si falla (sin internet...), se olvida para poder reintentarlo luego.
    return future.catchError((Object _) {
      _cache.remove(keyword);
      return null;
    });
  }

  static Future<int?> _fetch(String keyword) async {
    await _acquire();
    try {
      final uri = Uri.parse(
        'https://api.arasaac.org/v1/pictograms/es/bestsearch/'
        '${Uri.encodeComponent(keyword)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      // 404: la palabra no tiene ningún pictograma.
      if (res.statusCode == 404) return null;
      if (res.statusCode != 200) {
        throw Exception('ARASAAC respondió ${res.statusCode}');
      }
      final list = jsonDecode(res.body) as List;
      if (list.isEmpty) return null;
      return (list.first as Map)['_id'] as int;
    } finally {
      _release();
    }
  }

  static Future<void> _acquire() async {
    if (_running < _maxParallel) {
      _running++;
      return;
    }
    final waiter = Completer<void>();
    _waiting.add(waiter);
    await waiter.future;
  }

  static void _release() {
    if (_waiting.isNotEmpty) {
      // El hueco pasa directamente al siguiente que esperaba.
      _waiting.removeAt(0).complete();
    } else {
      _running--;
    }
  }
}

// endregion

// region Imagen

/// Dibuja el pictograma de ARASAAC. Si tarda en cargar muestra una ruedecita
/// y si falla (sin internet, CORS, palabra sin pictograma...) un icono de
/// "no disponible".
class LoginPictoImage extends StatefulWidget {
  /// Pictograma que se dibuja.
  final LoginPicto picto;

  /// Lado del cuadrado donde se dibuja (ancho = alto).
  final double size;

  /// Crea la imagen del pictograma con el tamaño indicado.
  const LoginPictoImage(this.picto, {super.key, required this.size});

  @override
  State<LoginPictoImage> createState() => _LoginPictoImageState();
}

class _LoginPictoImageState extends State<LoginPictoImage> {
  // ID del pictograma (null = todavía no se sabe o no existe).
  late Future<int?> _id;

  @override
  void initState() {
    super.initState();
    _id = _resolve();
  }

  @override
  void didUpdateWidget(LoginPictoImage old) {
    super.didUpdateWidget(old);
    if (old.picto != widget.picto) _id = _resolve();
  }

  Future<int?> _resolve() => widget.picto.id != null
      ? Future.value(widget.picto.id)
      : ArasaacIds.of(widget.picto.keyword);

  @override
  Widget build(BuildContext context) {
    final size = widget.size;

    // Si el ID está fijado a mano, no hace falta buscarlo.
    final fixed = widget.picto.id;
    if (fixed != null) return _image(context, fixed);

    return FutureBuilder<int?>(
      future: _id,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _loading(size);
        }
        final id = snapshot.data;
        if (id == null) return _notAvailable(context, size);
        return _image(context, id);
      },
    );
  }

  Widget _image(BuildContext context, int id) {
    final size = widget.size;
    return Image.network(
      LoginPicto.urlFor(id),
      width: size,
      height: size,
      // Encoge la imagen para que quepa entera, sin deformarla ni recortarla.
      fit: BoxFit.contain,
      // Texto que leen los lectores de pantalla.
      semanticLabel: widget.picto.label,
      loadingBuilder: (context, child, progress) {
        // progress == null significa que ya ha cargado: se muestra la imagen.
        if (progress == null) return child;
        return _loading(size);
      },
      errorBuilder: (context, error, stackTrace) =>
          _notAvailable(context, size),
    );
  }

  // Una ruedecita en un cuadrado del mismo tamaño, para que la pantalla no
  // "salte" al terminar de cargar.
  Widget _loading(double size) {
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
  }

  Widget _notAvailable(BuildContext context, double size) {
    // Color principal del tema; solo se usa para el icono de error.
    final color = Theme.of(context).colorScheme.primary;
    return Icon(Icons.image_not_supported, size: size, color: color);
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

// El teclado enseña como mucho 5 columnas y 3 filas. Si no caben, se quitan
// columnas o filas y salen más páginas. Así NUNCA hay scroll.
const _maxColumns = 5;
const _minColumns = 2;
const _maxRows = 3;

// Tamaños mínimos. Antes de bajar de aquí, se pasa a otra página.
const _minCellWidth = 72.0;
const _minCellHeight = 84.0;
const _minPictoSize = 36.0;
const _minTabWidth = 64.0;

// Por debajo de este ancho se usa el diseño de móvil, y por debajo de esta
// altura se compacta la parte de arriba (móvil en horizontal).
const _compactWidth = 600.0;
const _shortHeight = 500.0;

/// Casilla con lo elegido, borrar y, debajo, el teclado: una fila de
/// categorías arriba (dentro del mismo marco) y los pictogramas de la
/// categoría elegida debajo. Fuera del marco, a los lados de la fila de
/// categorías, hay dos flechas para pasar a la categoría anterior o siguiente.
///
/// Tamaño: si la pantalla le da una altura limitada (por ejemplo dentro de
/// un Expanded), el teclado se estira para ocupar justo ese hueco y los
/// botones se adaptan, sin scroll. Si no hay límite de altura (dentro de un
/// SingleChildScrollView), usa botones de 100 px de alto.
///
/// La lista elegida (`value`, posiciones de `loginPictos`) la guarda la
/// pantalla; aquí solo se guarda qué categoría y qué página se están viendo.
class PictoSequencePicker extends StatefulWidget {
  /// Posiciones elegidas hasta ahora (máximo `loginPictoLength`).
  final List<int> value;

  /// Se invoca cuando cambia la secuencia de pictogramas elegida.
  final ValueChanged<List<int>> onChanged;

  /// false = botones bloqueados (por ejemplo, mientras se envía).
  final bool enabled;

  /// Si no es null, junto a la casilla se enseña la traducción a texto:
  /// "Usuario: perro".
  final String? textLabel;

  /// true = centrado (login del alumno); false = a la izquierda (menús de
  /// tutor y administración).
  final bool centered;

  /// Si no es null, SOLO se puede elegir ese pictograma (posición en
  /// `loginPictos`) y el resto sale en gris. Se usa en el paso de la
  /// contraseña, que tiene que coincidir con el del usuario. Además, se
  /// enseña directamente su categoría y su página, y no se puede cambiar.
  final int? onlyIndex;

  /// true = solo se dibuja el teclado (categorías y pictogramas), sin la
  /// casilla ni el botón de borrar. Lo usa el teclado de las actividades
  /// (TaskPictoKeyboard) para verse igual que el del login.
  final bool keyboardOnly;

  /// Si no es null, el selector funciona como teclado suelto: cada pictograma
  /// pulsado se entrega aquí y NO se guarda nada en `value` (ni hay límite de
  /// pictogramas ni reglas de usuario/contraseña). `value` y `onChanged` se
  /// ignoran.
  final ValueChanged<LoginPicto>? onPicked;

  /// Crea el selector de secuencia de pictogramas.
  const PictoSequencePicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.textLabel,
    this.centered = true,
    this.onlyIndex,
    this.keyboardOnly = false,
    this.onPicked,
  });

  @override
  State<PictoSequencePicker> createState() => _PictoSequencePickerState();
}

class _PictoSequencePickerState extends State<PictoSequencePicker> {
  // Categoría que se está viendo y posición (dentro de ella) del primer
  // pictograma en pantalla. No se guarda el número de página porque cambia
  // al girar el móvil o redimensionar la ventana.
  late int _category;
  int _offset = 0;

  // Se recalculan en cada build según el tamaño disponible.
  bool _compact = false;
  bool _short = false;

  double get _tabsHeight => _short ? 64 : 80;

  @override
  void initState() {
    super.initState();
    // Se empieza en el pictograma obligatorio o, si no hay, en el ya elegido.
    final first =
        widget.onlyIndex ??
        (widget.value.isNotEmpty ? widget.value.first : null);
    if (first != null) {
      _category = loginCategoryOf(first);
      _offset = first - loginCategoryStarts[_category];
    } else {
      _category = 0;
    }
  }

  // Categoría y posición que se enseñan: las del pictograma obligatorio, si
  // lo hay.
  int get _shownCategory =>
      widget.onlyIndex != null ? loginCategoryOf(widget.onlyIndex!) : _category;

  int get _shownOffset => widget.onlyIndex != null
      ? widget.onlyIndex! - loginCategoryStarts[_shownCategory]
      : _offset;

  // ¿Se puede cambiar de categoría o de página?
  bool get _canNavigate => widget.enabled && widget.onlyIndex == null;

  // Regla: con un solo pictograma por paso, cuando ya hay uno elegido se
  // bloquean todos. Si `onlyIndex` viene, solo ese está activo (contraseña).
  bool _isAllowed(int index) {
    // Teclado suelto (actividades): se puede pulsar cualquiera, las veces que
    // haga falta.
    if (widget.onPicked != null) return widget.enabled;
    if (!widget.enabled || widget.value.length >= loginPictoLength) {
      return false;
    }
    if (widget.onlyIndex != null) return index == widget.onlyIndex;
    return widget.value.isEmpty || widget.value.first == index;
  }

  // Cambia de sección (desde las pestañas o las flechas) y lee su nombre.
  void _goToCategory(int category) {
    PictoSpeech.speak(loginCategories[category].name);
    setState(() {
      _category = category;
      _offset = 0;
    });
  }

  void _add(int index) {
    final picto = loginPictos[index];
    PictoSpeech.speak(picto.label);

    if (!_isAllowed(index)) return;
    final onPicked = widget.onPicked;
    if (onPicked != null) {
      onPicked(picto);
      return;
    }
    widget.onChanged([...widget.value, index]);
  }

  void _removeLast() {
    if (!widget.enabled || widget.value.isEmpty) return;
    widget.onChanged(widget.value.sublist(0, widget.value.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final centered = widget.centered;

    return LayoutBuilder(
      builder: (context, constraints) {
        // ¿Nos dan una altura limitada? Entonces el teclado la ocupa entera.
        final bounded = constraints.hasBoundedHeight;
        _compact = constraints.maxWidth < _compactWidth;
        _short = bounded && constraints.maxHeight < _shortHeight;
        final keyboard = _buildKeyboard(context, bounded);

        return Column(
          mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: centered
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            if (!widget.keyboardOnly) ...[
              _buildTopRow(context),
              SizedBox(height: _short ? 8 : 16),
            ],
            if (bounded) Expanded(child: keyboard) else keyboard,
          ],
        );
      },
    );
  }

  // Fila de arriba: casilla con lo elegido, su traducción a texto y borrar.
  Widget _buildTopRow(BuildContext context) {
    final theme = Theme.of(context);
    final showText = widget.textLabel != null && widget.value.isNotEmpty;

    return Row(
      mainAxisAlignment: widget.centered
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      children: [
        for (var i = 0; i < loginPictoLength; i++) ...[
          _buildSlot(context, i),
          const SizedBox(width: 16),
        ],
        if (showText) ...[
          Flexible(
            child: Semantics(
              liveRegion: true,
              child: Text(
                '${widget.textLabel}: ${loginTextOf(widget.value)}',
                style: theme.textTheme.titleMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
        IconButton.filledTonal(
          tooltip: 'Borrar el pictograma',
          iconSize: 32,
          constraints: BoxConstraints(
            minWidth: _short ? 56 : 64,
            minHeight: _short ? 56 : 64,
          ),
          onPressed: widget.enabled ? _removeLast : null,
          icon: const Icon(Icons.backspace),
        ),
      ],
    );
  }

  // El teclado: un solo marco con las categorías arriba y los pictogramas
  // debajo. En pantallas anchas las flechas de categoría van fuera del marco;
  // en móvil van dentro de la fila de categorías, para no quitar ancho.
  Widget _buildKeyboard(BuildContext context, bool bounded) {
    final scheme = Theme.of(context).colorScheme;
    final category = _shownCategory;

    Widget tabs = _buildTabs(context, category);
    if (_compact) {
      tabs = Row(
        children: [
          _buildCategoryArrow(next: false, category: category),
          Expanded(child: tabs),
          _buildCategoryArrow(next: true, category: category),
        ],
      );
    }

    final body = LayoutBuilder(
      builder: (context, box) => _buildBody(context, box, category, bounded),
    );

    final frame = Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outline, width: 2),
      ),
      // Se recorta también por dentro del borde: si no, la esquina de la
      // pestaña elegida se pinta encima del borde redondeado.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
          children: [
            tabs,
            Container(height: 2, color: scheme.outline),
            if (bounded) Expanded(child: body) else body,
          ],
        ),
      ),
    );

    if (_compact) return frame;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildCategoryArrow(next: false, category: category),
        const SizedBox(width: 8),
        Expanded(child: frame),
        const SizedBox(width: 8),
        _buildCategoryArrow(next: true, category: category),
      ],
    );
  }

  // Flecha para ir a la categoría anterior o a la siguiente. Al cambiar de
  // categoría se vuelve a la primera página. En la primera y en la última
  // categoría la flecha correspondiente se bloquea.
  Widget _buildCategoryArrow({required bool next, required int category}) {
    final target = next ? category + 1 : category - 1;
    final valid = target >= 0 && target < loginCategories.length;
    final side = _compact ? 44.0 : 56.0;

    return SizedBox(
      width: side,
      // Misma altura que la fila de categorías, para quedar a su altura.
      height: _tabsHeight,
      child: Center(
        child: IconButton.filledTonal(
          tooltip: next ? 'Categoría siguiente' : 'Categoría anterior',
          iconSize: _compact ? 24 : 32,
          padding: EdgeInsets.zero,
          constraints: BoxConstraints(minWidth: side, minHeight: side),
          onPressed: (_canNavigate && valid)
              ? () => _goToCategory(target)
              : null,
          icon: Icon(next ? Icons.arrow_forward : Icons.arrow_back),
        ),
      ),
    );
  }

  // Calcula cuántos pictogramas caben y monta la cuadrícula con sus flechas
  // de página: a los lados en pantallas anchas y debajo en móvil.
  Widget _buildBody(
    BuildContext context,
    BoxConstraints box,
    int category,
    bool bounded,
  ) {
    final gap = _compact ? 8.0 : 12.0;
    const sideWidth = 64.0 + 8.0;
    const barHeight = 56.0;

    // Hueco que queda para la cuadrícula.
    final width = box.maxWidth - gap * 2 - (_compact ? 0 : sideWidth * 2);
    final height = box.maxHeight - gap * 2 - (_compact ? barHeight : 0);

    final columns = ((width + gap) / (_minCellWidth + gap)).floor().clamp(
      _minColumns,
      _maxColumns,
    );
    final rows = bounded
        ? ((height + gap) / (_minCellHeight + gap)).floor().clamp(1, _maxRows)
        : _maxRows;

    final perPage = columns * rows;
    final total = loginCategories[category].pictos.length;
    final pages = (total + perPage - 1) ~/ perPage;
    final page = _shownOffset ~/ perPage;

    // Pictogramas de esta página (posiciones en `loginPictos`).
    final categoryStart = loginCategoryStarts[category];
    final first = categoryStart + page * perPage;
    final end = (first + perPage).clamp(first, categoryStart + total);

    final grid = Padding(
      padding: EdgeInsets.all(gap),
      child: _buildGrid(context, first, end, columns, rows, gap, bounded),
    );

    Widget arrow(bool next) => _buildPageButton(
      next: next,
      page: page,
      pages: pages,
      perPage: perPage,
    );
    final counter = Text(
      '${page + 1}/$pages',
      style: Theme.of(context).textTheme.labelLarge,
    );

    if (_compact) {
      return Column(
        mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (bounded) Expanded(child: grid) else grid,
          SizedBox(
            height: barHeight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                arrow(false),
                const SizedBox(width: 24),
                counter,
                const SizedBox(width: 24),
                arrow(true),
              ],
            ),
          ),
        ],
      );
    }

    Widget side(bool next) => SizedBox(
      width: 64,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [arrow(next), const SizedBox(height: 4), counter],
      ),
    );

    return Row(
      children: [
        const SizedBox(width: 8),
        side(false),
        Expanded(child: grid),
        side(true),
        const SizedBox(width: 8),
      ],
    );
  }

  // Botón para pasar de página.
  Widget _buildPageButton({
    required bool next,
    required int page,
    required int pages,
    required int perPage,
  }) {
    final target = next ? page + 1 : page - 1;
    final valid = target >= 0 && target < pages;

    return IconButton.filledTonal(
      tooltip: next ? 'Más pictogramas' : 'Pictogramas anteriores',
      iconSize: _compact ? 28 : 36,
      constraints: BoxConstraints(
        minWidth: _compact ? 48 : 56,
        minHeight: _compact ? 48 : 56,
      ),
      onPressed: (_canNavigate && valid)
          ? () => setState(() => _offset = target * perPage)
          : null,
      icon: Icon(next ? Icons.chevron_right : Icons.chevron_left),
    );
  }

  // Cuadrícula de `columns` x `rowCount`. Si la última página no está llena,
  // los huecos que sobran se quedan vacíos para que nada se mueva.
  Widget _buildGrid(
    BuildContext context,
    int first,
    int end,
    int columns,
    int rowCount,
    double gap,
    bool bounded,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];

    for (var r = 0; r < rowCount; r++) {
      final cells = <Widget>[];
      for (var c = 0; c < columns; c++) {
        final i = first + r * columns + c;
        cells.add(
          Expanded(
            child: i < end
                ? _buildPictoButton(context, i, scheme)
                : const SizedBox.shrink(),
          ),
        );
        if (c < columns - 1) cells.add(SizedBox(width: gap));
      }

      final row = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: cells,
      );
      // Con altura limitada, las filas se reparten el hueco; si no, 100 px.
      rows.add(
        bounded ? Expanded(child: row) : SizedBox(height: 100, child: row),
      );
      if (r < rowCount - 1) rows.add(SizedBox(height: gap));
    }

    return Column(
      mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
      children: rows,
    );
  }

  // Fila de categorías. Si no caben todas, se enseñan por grupos: las flechas
  // de categoría van pasando de un grupo al siguiente, sin scroll.
  Widget _buildTabs(BuildContext context, int shown) {
    final scheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: _tabsHeight,
      child: LayoutBuilder(
        builder: (context, box) {
          final total = loginCategories.length;
          final visible = (box.maxWidth / _minTabWidth).floor().clamp(1, total);
          // El último grupo se rellena con las anteriores para no dejar huecos.
          final start = (shown ~/ visible * visible).clamp(0, total - visible);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var c = start; c < start + visible; c++) ...[
                if (c > start)
                  Container(width: 1, color: scheme.outlineVariant),
                Expanded(child: _buildTab(context, c, selected: c == shown)),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildTab(BuildContext context, int c, {required bool selected}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final category = loginCategories[c];
    final color = selected ? scheme.primary : scheme.onSurface;
    final iconSize = _short ? 30.0 : 40.0;

    final tab = Semantics(
      button: true,
      selected: selected,
      label: 'Categoría ${category.name}',
      excludeSemantics: true,
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        child: InkWell(
          onTap: _canNavigate ? () => _goToCategory(c) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            // Subrayado grueso bajo la categoría elegida.
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? scheme.primary : Colors.transparent,
                  width: 5,
                ),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Picto descargado; si no hay o falla, el icono.
                if (category.image == null)
                  Icon(category.icon, size: iconSize, color: color)
                else
                  Image.asset(
                    'assets/pictos/${category.image}',
                    width: iconSize,
                    height: iconSize,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        Icon(category.icon, size: iconSize, color: color),
                  ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    category.name,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Categorías bloqueadas (paso de la contraseña): más apagadas.
    if (!_canNavigate && !selected) return Opacity(opacity: 0.45, child: tab);
    return tab;
  }

  // Casilla donde se ve el pictograma elegido en la posición `i` (con su
  // nombre debajo) o un hueco vacío.
  Widget _buildSlot(BuildContext context, int i) {
    final scheme = Theme.of(context).colorScheme;
    final picto = i < widget.value.length ? loginPictos[widget.value[i]] : null;

    return Semantics(
      // El lector de pantalla anuncia el pictograma al elegirlo.
      liveRegion: true,
      label: picto == null
          ? 'Pictograma ${i + 1}: vacío'
          : 'Pictograma ${i + 1}: ${picto.label}',
      excludeSemantics: true,
      child: Container(
        width: _short ? 80 : 120,
        height: _short ? 72 : 112,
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
                      LoginPictoImage(picto, size: _short ? 44 : 72),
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
  }

  // Botón para elegir el pictograma `i`. Se adapta al hueco que le toque:
  // el dibujo y el texto crecen o se encogen con él.
  Widget _buildPictoButton(BuildContext context, int i, ColorScheme scheme) {
    final picto = loginPictos[i];
    final allowed = _isAllowed(i);
    final textStyle = Theme.of(context).textTheme.titleMedium;

    final button = Semantics(
      button: true,
      // Los lectores de pantalla avisan de que no se puede pulsar.
      enabled: allowed,
      label: picto.label,
      excludeSemantics: true,
      child: Material(
        color: scheme.primaryContainer.withAlpha(110),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: allowed ? () => _add(i) : null,
          child: LayoutBuilder(
            builder: (context, box) {
              // El dibujo ocupa algo más de la mitad del alto, sin pasar
              // del ancho disponible.
              final byHeight = box.maxHeight * 0.52;
              final byWidth = box.maxWidth * 0.7;
              final imageSize = (byHeight < byWidth ? byHeight : byWidth).clamp(
                _minPictoSize,
                80.0,
              );

              // Si aun así no cabe (letra muy grande), se encoge todo.
              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: box.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LoginPictoImage(picto, size: imageSize.toDouble()),
                        const SizedBox(height: 4),
                        // Las palabras largas ("Helicóptero") se encogen en
                        // vez de desbordar la casilla.
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(picto.label, style: textStyle),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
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