import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Servicio de texto a voz para leer etiquetas de pictogramas.
class PictoSpeech {
  PictoSpeech._();

  static final FlutterTts _tts = FlutterTts();
  static bool _initialized = false;
  static bool _initializing = false;

  static Future<void> _ensureInit() async {
    if (_initialized) return;
    if (_initializing) {
      while (_initializing) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      return;
    }
    _initializing = true;
    try {
      await _tts.setLanguage('es-ES');
      await _tts.setSpeechRate(0.55);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(false);
      _initialized = true;
    } catch (e) {
      debugPrint('Error inicializando TTS: $e');
    } finally {
      _initializing = false;
    }
  }

  /// Inicializa el motor de voz de forma perezosa y segura.
  static Future<void> init() => _ensureInit();

  /// Lee en voz alta el texto indicado, ignorando cadenas vacías.
  static void speak(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;

    () async {
      await _ensureInit();
      if (!_initialized) return;
      try {
        await _tts.stop();
        var result = await _tts.speak(clean);
        if (result == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          result = await _tts.speak(clean);
        }
      } catch (e) {
        debugPrint('Error al leer en voz alta "$clean": $e');
      }
    }();
  }

  /// Detiene cualquier lectura en curso.
  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
