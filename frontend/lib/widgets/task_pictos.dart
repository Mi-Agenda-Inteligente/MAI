import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'login_pictos.dart' show PictoSequencePicker;

// Pictogramas para tareas y actividades, organizados por categorías, y el
// teclado para elegirlos. Parte del teclado del login (login_pictos.dart),
// pero sin sus reglas: aquí no hay límite de pictogramas, se pueden repetir
// y no se traducen a usuario ni contraseña.
//
// La lista es independiente de la del login a propósito: aquí se pueden
// cambiar, añadir o quitar pictogramas sin afectar a las cuentas de los
// alumnos.
//
// Las imágenes son de ARASAAC (https://arasaac.org). Los IDs no están
// escritos a mano: se buscan en la API por palabra y se guardan en memoria
// (ver TaskArasaacIds). Si alguna palabra sale con un dibujo que no te
// gusta, fija su ID a mano: _p('Rosa', id: 1234).

// region Datos

/// Un pictograma del teclado: lo que se ve y cómo se busca en ARASAAC.
class TaskPicto {
  /// Nombre que se muestra en pantalla y que leen los lectores de pantalla.
  final String label;

  /// Id del pictograma en ARASAAC. Si es null, se busca en la API con
  /// `keyword`. Se rellena a mano solo para fijar un dibujo concreto.
  final int? id;

  /// Palabra con la que se busca en ARASAAC. Si es null, la etiqueta.
  final String? search;

  /// Crea un pictograma de tarea con su etiqueta y búsqueda opcionales.
  const TaskPicto(this.label, {this.id, this.search});

  /// Palabra clave usada para buscar el pictograma en ARASAAC.
  String get keyword => search ?? label.toLowerCase();

  /// Id definitivo: el fijado a mano o el que devuelve ARASAAC (null si la
  /// palabra no tiene pictograma o no hay conexión).
  Future<int?> resolveId() async => id ?? await TaskArasaacIds.of(keyword);

  /// URL de la imagen del pictograma para un id de ARASAAC.
  static String urlFor(int id) =>
      'https://api.arasaac.org/v1/pictograms/$id?download=false';
}

/// Una categoría: su nombre, su icono y sus pictogramas.
class TaskCategory {
  /// Nombre visible de la categoría.
  final String name;
  /// Icono de reserva de la categoría.
  final IconData icon;
  /// Pictogramas que componen la categoría.
  final List<TaskPicto> pictos;

  /// Crea una categoría con su nombre, icono y pictogramas.
  const TaskCategory(this.name, this.icon, this.pictos);
}

// Atajo para que la lista se lea mejor.
TaskPicto _p(String label, {int? id, String? search}) =>
    TaskPicto(label, id: id, search: search);

/// Las categorías, en el orden en que salen en pantalla.
final List<TaskCategory> taskCategories = [
  TaskCategory('Animales', Icons.pets, [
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
  TaskCategory('Comida', Icons.restaurant, [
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
  TaskCategory('Juegos', Icons.toys, [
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
  TaskCategory('Transporte', Icons.directions_car, [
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
  TaskCategory('Casa', Icons.home, [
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
  TaskCategory('Ropa', Icons.checkroom, [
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
  TaskCategory('Naturaleza', Icons.park, [
    _p('Sol', id: 7252),
    _p('Luna', id: 2933),
    _p('Estrella', id: 2752),
    _p('Nube'),
    _p('Lluvia'),
    _p('Nieve'),
    _p('Viento'),
    _p('Arcoíris'),
    _p('Tormenta'),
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
  TaskCategory('Colores', Icons.palette, [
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
  TaskCategory('Cuerpo', Icons.emoji_emotions, [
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
  ]),
  TaskCategory('Acciones', Icons.directions_run, [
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
  TaskCategory('Gente', Icons.school, [
    _p('Niño'),
    _p('Niña'),
    _p('Bebé'),
    _p('Mamá'),
    _p('Papá'),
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

// endregion

// region Búsqueda de IDs y etiquetas en ARASAAC

/// Busca en ARASAAC el ID del pictograma de una palabra (el mejor resultado
/// de /bestsearch, en español) y lo guarda en memoria para no repetir la
/// petición. Hace como mucho 6 peticiones a la vez para no saturar la API.
class TaskArasaacIds {
  static final Map<String, Future<int?>> _cache = {};
  static final Map<int, Future<String?>> _labelCache = {};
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

  /// Busca y memoriza la etiqueta de ARASAAC de un pictograma por su id.
  static Future<String?> labelOf(int id) {
    final future = _labelCache.putIfAbsent(id, () => _fetchLabel(id));
    return future.catchError((Object _) {
      _labelCache.remove(id);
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

  static Future<String?> _fetchLabel(int id) async {
    await _acquire();
    try {
      final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/es/$id');
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode == 404) return null;
      if (res.statusCode != 200) {
        throw Exception('ARASAAC respondió ${res.statusCode}');
      }
      final data = jsonDecode(res.body);
      if (data is Map) {
        final keywords = data['keywords'];
        if (keywords is List && keywords.isNotEmpty) {
          final first = keywords.first;
          if (first is Map && first['keyword'] is String) {
            return first['keyword'] as String;
          }
        }
      }
      return null;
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
/// y si falla (sin internet, palabra sin pictograma...) un icono de
/// "no disponible".
class TaskPictoImage extends StatefulWidget {
  /// Pictograma que se dibuja.
  final TaskPicto picto;

  /// Lado del cuadrado donde se dibuja (ancho = alto).
  final double size;

  /// Crea la imagen del pictograma con el tamaño indicado.
  const TaskPictoImage(this.picto, {super.key, required this.size});

  @override
  State<TaskPictoImage> createState() => _TaskPictoImageState();
}

class _TaskPictoImageState extends State<TaskPictoImage> {
  late Future<int?> _id;

  @override
  void initState() {
    super.initState();
    _id = widget.picto.resolveId();
  }

  @override
  void didUpdateWidget(TaskPictoImage old) {
    super.didUpdateWidget(old);
    if (old.picto != widget.picto) _id = widget.picto.resolveId();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;

    // Si el ID está fijado a mano, no hace falta esperar a la búsqueda.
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
      TaskPicto.urlFor(id),
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: widget.picto.label,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : _loading(size),
      errorBuilder: (context, error, stackTrace) =>
          _notAvailable(context, size),
    );
  }

  // Una ruedecita en un cuadrado del mismo tamaño, para que nada "salte".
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
    final color = Theme.of(context).colorScheme.primary;
    return Icon(Icons.image_not_supported, size: size, color: color);
  }
}

// endregion

// region Teclado

// Teclado de pictogramas de las actividades. Es EXACTAMENTE el del login del
// alumno (PictoSequencePicker, en login_pictos.dart) pero sin casilla ni
// borrar y sin reglas: cada vez que se pulsa un pictograma se llama a
// `onPicked`, y la pantalla decide qué hacer con él. Así los dos teclados se
// ven y se comportan igual (móvil, tableta, categorías, páginas, voz...) y
// solo hay un sitio que mantener.
//
// Las listas de pictogramas de los dos son prácticamente las mismas (298 en
// 11 categorías). Si cambia la del login (loginCategories), cambia también
// aquí; `taskCategories` (más arriba) ya no la usa el teclado.
//
// Tamaño: con altura limitada (por ejemplo dentro de un Expanded) ocupa
// justo ese hueco, sin scroll.
/// Teclado de pictogramas para actividades, con el mismo aspecto que el del
/// login del alumno.
class TaskPictoKeyboard extends StatelessWidget {
  /// Callback que recibe cada pictograma pulsado.
  final ValueChanged<TaskPicto> onPicked;

  /// false = todo bloqueado (por ejemplo, mientras se guarda).
  final bool enabled;

  /// Crea el teclado de pictogramas con el callback de selección.
  const TaskPictoKeyboard({
    super.key,
    required this.onPicked,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return PictoSequencePicker(
      // Teclado suelto: no se guarda nada aquí.
      value: const [],
      onChanged: (_) {},
      enabled: enabled,
      keyboardOnly: true,
      onPicked: (p) => onPicked(
        // La misma palabra de búsqueda que usó el teclado para dibujarlo, así
        // el id que se guarda es el del dibujo que se ha pulsado.
        TaskPicto(p.label, id: p.id, search: p.keyword),
      ),
      );
  }
}

// endregion
