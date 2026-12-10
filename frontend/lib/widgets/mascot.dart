import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Mascota de la app. Está quieta (primer fotograma de la primera animación)
// y, al pulsarla, reproduce UNA de sus animaciones al azar y vuelve a
// quedarse quieta.
//   const Mascot(size: 140)
class Mascot extends StatefulWidget {
  /// Ancho y alto en píxeles.
  final double size;

  /// Texto para lectores de pantalla. Si es null, se usa uno por defecto.
  final String? semanticLabel;

  const Mascot({super.key, this.size = 120, this.semanticLabel});

  /// Animaciones. La PRIMERA es la que se queda en reposo (su primer
  /// fotograma). Al pulsar se elige una cualquiera de la lista.
  static const animations = [
    'assets/images/boing-transparent.webp',
    'assets/images/saludo_bajos_estimulos-transparent.webp',
  ];

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> {
  final _random = Random();

  // Bytes de cada animación (se leen una vez).
  final List<Uint8List> _bytes = [];

  // Fotograma que se ve en este momento y fotograma de reposo.
  ui.Image? _frame;
  ui.Image? _rest;

  // true mientras se reproduce; durante ese tiempo se ignoran más pulsaciones.
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Lee los archivos y deja puesto el fotograma de reposo.
  Future<void> _load() async {
    try {
      for (final path in Mascot.animations) {
        final data = await rootBundle.load(path);
        _bytes.add(data.buffer.asUint8List());
      }
      final codec = await ui.instantiateImageCodec(_bytes.first);
      final first = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) return;
      setState(() {
        _rest = first.image;
        _frame = first.image;
      });
    } catch (e) {
      // Si falla, la mascota no se ve; la pantalla sigue bien.
      debugPrint('No he podido cargar la mascota: $e');
    }
  }

  // Evita duraciones de 0 ms, que algunos archivos traen.
  Duration _safe(Duration d) =>
      d < const Duration(milliseconds: 20) ? const Duration(milliseconds: 20) : d;

  // Elige una animación al azar, la reproduce una vez y vuelve al reposo.
  Future<void> _play() async {
    if (_playing || _bytes.isEmpty) return;
    setState(() => _playing = true);

    // Códec nuevo en cada pulsación: así siempre empieza en el fotograma 0.
    final codec = await ui.instantiateImageCodec(
      _bytes[_random.nextInt(_bytes.length)],
    );
    try {
      for (var i = 0; i < codec.frameCount; i++) {
        final next = await codec.getNextFrame();
        if (!mounted) return;
        setState(() => _frame = next.image);
        await Future.delayed(_safe(next.duration));
        if (!mounted) return;
      }
    } finally {
      codec.dispose();
    }

    if (mounted) {
      setState(() {
        _frame = _rest;
        _playing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    // Mientras carga (o si falla) se reserva el hueco para que no salte la pantalla.
    if (frame == null) {
      return SizedBox(width: widget.size, height: widget.size);
    }

    return Semantics(
      button: true,
      label: widget.semanticLabel ?? 'Mascota. Pulsa para que se mueva',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _play,
        child: RawImage(
          image: frame,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}