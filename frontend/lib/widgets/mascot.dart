import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/session.dart';

/// Mascota de la app. Está quieta (primer fotograma) y, al pulsarla,
/// reproduce UNA animación y vuelve a quedarse quieta. Si hay menos estímulos
/// activados, permanece siempre quieta sin reproducir animaciones.
///   const Pet(size: 140)                       -> animación al azar
///   Pet(size: 300, animation: Pet.greeting, autoPlay: true)
class Pet extends StatefulWidget {
  // region Propiedades

  /// Ancho y alto en píxeles.
  final double size;

  /// Texto para lectores de pantalla. Si es null, se usa uno por defecto.
  final String? semanticLabel;

  /// Si se indica, solo se usa esta animación (en vez de elegir al azar).
  final String? animation;

  /// Si es true, se reproduce sola al aparecer (una vez), salvo con menos estímulos.
  final bool autoPlay;

  /// Si es true, fuerza el modo de menos estímulos (sin movimiento).
  final bool? lessStimuli;

  /// Crea la mascota con tamaño, animación y comportamiento opcionales.
  const Pet({
    super.key,
    this.size = 120,
    this.semanticLabel,
    this.animation,
    this.autoPlay = false,
    this.lessStimuli,
  });

  /// Animación de saludo.
  static const greeting =
      'assets/images/saludo_bajos_estimulos-transparent.webp';

  /// Animaciones normales. La PRIMERA es la del reposo.
  static const animations = [
    'assets/images/boing-transparent.webp',
    greeting,
    'assets/images/parpadeo-transparent.webp',
  ];

  // endregion

  @override
  State<Pet> createState() => _PetState();
}

class _PetState extends State<Pet> {
  // region Estado

  final _random = Random();
  final List<Uint8List> _bytes = [];

  ui.Image? _frame;
  ui.Image? _rest;
  bool _playing = false;

  List<String> get _paths =>
      widget.animation != null ? [widget.animation!] : Pet.animations;

  bool _isReducedMotion(BuildContext context, {bool listen = false}) {
    if (widget.lessStimuli != null) return widget.lessStimuli!;
    final session = listen ? context.watch<Session>() : context.read<Session>();
    return session.lessStimuli;
  }

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      for (final path in _paths) {
        final data = await rootBundle.load(path);
        _bytes.add(data.buffer.asUint8List());
      }
      final codec = await ui.instantiateImageCodec(_bytes.first);
      final first = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) return;
      final reduced = _isReducedMotion(context);
      setState(() {
        _rest = first.image;
        _frame = first.image;
      });
      if (widget.autoPlay && !reduced) _play();
    } catch (e) {
      debugPrint('No he podido cargar la mascota: $e');
    }
  }

  Duration _safe(Duration d) => d < const Duration(milliseconds: 20)
      ? const Duration(milliseconds: 20)
      : d;

  Future<void> _play() async {
    if (_playing || _bytes.isEmpty || _isReducedMotion(context)) return;
    setState(() => _playing = true);

    final codec = await ui.instantiateImageCodec(
      _bytes[_random.nextInt(_bytes.length)],
    );
    try {
      for (var i = 0; i < codec.frameCount; i++) {
        if (!mounted || _isReducedMotion(context)) return;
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

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame == null) {
      return SizedBox(width: widget.size, height: widget.size);
    }

    final reduced = _isReducedMotion(context, listen: true);
    final label = reduced
        ? (widget.semanticLabel ?? 'Mascota')
        : (widget.semanticLabel ?? 'Mascota. Pulsa para que se mueva');

    return Semantics(
      button: !reduced,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: reduced ? null : _play,
        child: RawImage(
          image: reduced ? (_rest ?? frame) : frame,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  // endregion
}
