import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../models/activity.dart';
import '../state/session.dart';
import '../widgets/back_button.dart';

// region Datos de entrada

// Lo que se le pasa al formulario por la ruta (`extra`).
class ActivityFormArgs {
  // Alumno al que pertenece la actividad.
  final String studentId;

  // Actividad que se edita. Si es null, el formulario es de alta.
  final Activity? activity;

  const ActivityFormArgs({required this.studentId, this.activity});
}

// endregion

// Formulario para crear (HU-31 y HU-25) o editar una actividad.
// Al guardar con éxito vuelve atrás con `true`, para que la lista se recargue.
class ActivityFormScreen extends StatefulWidget {
  final String studentId;
  final Activity? activity;

  const ActivityFormScreen({super.key, required this.studentId, this.activity});

  @override
  State<ActivityFormScreen> createState() => _ActivityFormScreenState();
}

class _ActivityFormScreenState extends State<ActivityFormScreen> {
  // region Estado

  // Título (obligatorio: texto, pictogramas o ambos) y descripción (opcional).
  // La API guarda una sola descripción y una sola lista de pictogramas, así
  // que al guardar se juntan con Activity.encodeText y Activity.encodePictos.
  final _title = TextEditingController();
  List<Picto> _titlePictos = [];
  final _description = TextEditingController();
  List<Picto> _descriptionPictos = [];

  // Día de inicio, día de fin y horas. Las horas empiezan en 08:00 - 09:00.
  late DateTime _startDate;
  late DateTime _endDate;
  TimeOfDay _start = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 9, minute: 0);

  // Mientras guarda se bloquean los botones.
  bool _saving = false;

  // Mensaje de error: de validación o de la API (null = sin error).
  String? _error;

  // true si se está editando una actividad que ya existe.
  bool get _editing => widget.activity != null;

  // endregion

  // region Ciclo de vida

  @override
  void initState() {
    super.initState();
    final a = widget.activity;
    if (a != null) {
      // Edición: se rellena con los datos de la actividad. El modelo ya
      // separó título y descripción al leer de la API.
      _title.text = a.title;
      _titlePictos = a.titlePictos.map(Picto.fromId).toList();
      _description.text = a.description;
      _descriptionPictos = a.descriptionPictos.map(Picto.fromId).toList();
      _startDate = a.startDate;
      _endDate = a.endDate;
      _start = _toTimeOfDay(a.start);
      _end = _toTimeOfDay(a.end);
    } else {
      // Alta: los dos días empiezan en hoy.
      final now = DateTime.now();
      _startDate = DateTime(now.year, now.month, now.day);
      _endDate = _startDate;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  // endregion

  // region Días y horas

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _startDate = picked;
      // Si el inicio pasa del fin, el fin se mueve con él.
      if (_endDate.isBefore(_startDate)) _endDate = _startDate;
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate,
      // El fin no puede ser antes del inicio.
      firstDate: _startDate,
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _endDate = picked);
  }

  // "08:30" (o "08:30:00") -> TimeOfDay.
  static TimeOfDay _toTimeOfDay(String time) {
    final parts = time.split(':');
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 0,
      minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
    );
  }

  // Minutos desde las 00:00, para comparar dos horas.
  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  // endregion

  // region Guardar

  // Valida y guarda: crea la actividad o, si se está editando, la modifica.
  Future<void> _save() async {
    final title = _title.text.trim();
    final description = _description.text.trim();

    // El título es obligatorio: hace falta texto, pictogramas o ambos.
    if (title.isEmpty && _titlePictos.isEmpty) {
      setState(
            () => _error = 'Pon un título: escribe algo o elige algún pictograma.',
      );
      return;
    }
    if (_endDate.isBefore(_startDate)) {
      setState(
            () => _error = 'El día de fin no puede ser antes del de inicio.',
      );
      return;
    }
    // La hora de fin solo se compara con la de inicio si es el mismo día.
    if (_endDate == _startDate && _minutes(_end) <= _minutes(_start)) {
      setState(
            () => _error = 'La hora de fin tiene que ser después de la de inicio.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final api = context.read<Session>().api;
      // La API recibe fecha y hora juntas: "2026-11-03T10:00:00".
      final startText = ApiClient.formatApiDateTime(
        _startDate,
        _start.hour,
        _start.minute,
      );
      final endText = ApiClient.formatApiDateTime(
        _endDate,
        _end.hour,
        _end.minute,
      );

      // La API solo tiene un texto y una lista de ids, así que se juntan
      // título y descripción (ver Activity.encodeText y Activity.encodePictos).
      final text = Activity.encodeText(title, description);
      final pictogramas = Activity.encodePictos(
        _titlePictos.map((p) => p.id).toList(),
        _descriptionPictos.map((p) => p.id).toList(),
      );

      final existing = widget.activity;
      if (existing == null) {
        await api.createActivity(
          widget.studentId,
          pictogramas: pictogramas,
          description: text,
          start: startText,
          end: endText,
        );
      } else {
        await api.updateActivity(
          widget.studentId,
          existing.id,
          pictogramas: pictogramas,
          description: text,
          start: startText,
          end: endText,
        );
      }
      if (!mounted) return;
      // Vuelve a la lista avisando de que hay que recargarla.
      context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // Si la sesión caducó, se cierra y el router vuelve al login.
      if (e.isUnauthorized) context.read<Session>().logout();
    } catch (e) {
      // Por ejemplo, una respuesta con un formato inesperado.
      debugPrint('Error al guardar la actividad: $e');
      if (!mounted) return;
      setState(() => _error = 'No he podido guardar la actividad.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // endregion

  // region Interfaz

  @override
  Widget build(BuildContext context) {
    final isStaff = context.watch<Session>().isStaff;
    final theme = Theme.of(context);
    final text = theme.textTheme;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: AppBackButton.width,
        leading: AppBackButton(onPressed: _saving ? null : () => context.pop()),
      ),
      body: SafeArea(
        child: Align(
          // Tutores y administración, a la izquierda; alumnos, centrado.
          alignment: isStaff ? Alignment.topLeft : Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(32),
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _editing ? 'Editar actividad' : 'Nueva actividad',
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: 32),

                // Título (obligatorio): texto, pictogramas o ambos.
                _PictoTextField(
                  controller: _title,
                  label: 'Título',
                  maxLines: 1,
                  pictos: _titlePictos,
                  onPictosChanged: (list) =>
                      setState(() => _titlePictos = list),
                ),
                const SizedBox(height: 24),

                // Descripción (opcional): texto, pictogramas o ambos.
                _PictoTextField(
                  controller: _description,
                  label: 'Descripción (opcional)',
                  maxLines: 3,
                  pictos: _descriptionPictos,
                  onPictosChanged: (list) =>
                      setState(() => _descriptionPictos = list),
                ),
                const SizedBox(height: 24),

                // Día de inicio y de fin.
                Row(
                  children: [
                    Expanded(
                      child: _PickerButton(
                        icon: Icons.calendar_today,
                        label: 'Desde',
                        value: ApiClient.formatDate(_startDate),
                        onPressed: _pickStartDate,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _PickerButton(
                        icon: Icons.event,
                        label: 'Hasta',
                        value: ApiClient.formatDate(_endDate),
                        onPressed: _pickEndDate,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Hora de inicio y de fin (reloj digital).
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _DigitalTimeField(
                        label: 'Inicio',
                        value: _start,
                        onChanged: (t) => setState(() => _start = t),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _DigitalTimeField(
                        label: 'Fin',
                        value: _end,
                        onChanged: (t) => setState(() => _end = t),
                      ),
                    ),
                  ],
                ),

                // Error de validación o de la API.
                if (_error != null) ...[
                  const SizedBox(height: 24),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: text.titleMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),

                // Guardar y cancelar.
                Row(
                  children: [
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      )
                          : const Text('Guardar'),
                    ),
                    const SizedBox(width: 12),
                    TextButton(
                      onPressed: _saving ? null : () => context.pop(),
                      child: const Text('Cancelar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

// endregion
}

// region Botón de selector

// Botón grande que muestra lo elegido ("Desde: 04/11/26") y abre su selector.
class _PickerButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onPressed;

  const _PickerButton({
    required this.icon,
    required this.label,
    required this.value,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$label: $value. Pulsa para cambiarlo',
      excludeSemantics: true,
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: onPressed,
          icon: Icon(icon, size: 28),
          label: Text('$label: $value'),
        ),
      ),
    );
  }
}

// endregion

// region Reloj digital

// Hora en formato digital "08:30". Se cambia escribiendo las cifras o con las
// flechas de arriba y abajo de las horas y de los minutos.
class _DigitalTimeField extends StatefulWidget {
  final String label;
  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;

  const _DigitalTimeField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_DigitalTimeField> createState() => _DigitalTimeFieldState();
}

class _DigitalTimeFieldState extends State<_DigitalTimeField> {
  final _hFocus = FocusNode();
  final _mFocus = FocusNode();
  late final _h = TextEditingController(text: _two(widget.value.hour));
  late final _m = TextEditingController(text: _two(widget.value.minute));

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  void initState() {
    super.initState();
    // Al salir de una casilla se deja con dos cifras ("5" -> "05").
    _hFocus.addListener(() {
      if (!_hFocus.hasFocus) _h.text = _two(widget.value.hour);
    });
    _mFocus.addListener(() {
      if (!_mFocus.hasFocus) _m.text = _two(widget.value.minute);
    });
  }

  @override
  void didUpdateWidget(_DigitalTimeField old) {
    super.didUpdateWidget(old);
    // Cambio desde fuera o con las flechas: se refleja en las casillas.
    if (int.tryParse(_h.text) != widget.value.hour) {
      _h.text = _two(widget.value.hour);
    }
    if (int.tryParse(_m.text) != widget.value.minute) {
      _m.text = _two(widget.value.minute);
    }
  }

  @override
  void dispose() {
    _hFocus.dispose();
    _mFocus.dispose();
    _h.dispose();
    _m.dispose();
    super.dispose();
  }

  void _stepHour(int delta) => widget.onChanged(
    TimeOfDay(
      hour: (widget.value.hour + delta + 24) % 24,
      minute: widget.value.minute,
    ),
  );

  void _stepMinute(int delta) => widget.onChanged(
    TimeOfDay(
      hour: widget.value.hour,
      minute: (widget.value.minute + delta + 60) % 60,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      container: true,
      label:
      '${widget.label}: ${_two(widget.value.hour)}:${_two(widget.value.minute)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _digitColumn(
                controller: _h,
                focus: _hFocus,
                max: 23,
                upTooltip: 'Subir hora',
                downTooltip: 'Bajar hora',
                onUp: () => _stepHour(1),
                onDown: () => _stepHour(-1),
                onTyped: (v) => widget.onChanged(
                  TimeOfDay(hour: v, minute: widget.value.minute),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(':', style: theme.textTheme.displaySmall),
              ),
              _digitColumn(
                controller: _m,
                focus: _mFocus,
                max: 59,
                upTooltip: 'Subir minutos',
                downTooltip: 'Bajar minutos',
                onUp: () => _stepMinute(1),
                onDown: () => _stepMinute(-1),
                onTyped: (v) => widget.onChanged(
                  TimeOfDay(hour: widget.value.hour, minute: v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Una casilla (horas o minutos) con su flecha arriba y abajo.
  Widget _digitColumn({
    required TextEditingController controller,
    required FocusNode focus,
    required int max,
    required String upTooltip,
    required String downTooltip,
    required VoidCallback onUp,
    required VoidCallback onDown,
    required ValueChanged<int> onTyped,
  }) {
    final style = Theme.of(context).textTheme.displaySmall;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: upTooltip,
          iconSize: 36,
          icon: const Icon(Icons.keyboard_arrow_up),
          onPressed: onUp,
        ),
        SizedBox(
          width: 80,
          child: TextField(
            controller: controller,
            focusNode: focus,
            textAlign: TextAlign.center,
            style: style,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
              _MaxValueFormatter(max),
            ],
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
            // Al pulsar se selecciona todo, para escribir encima directamente.
            onTap: () => controller.selection = TextSelection(
              baseOffset: 0,
              extentOffset: controller.text.length,
            ),
            onChanged: (t) {
              final v = int.tryParse(t);
              if (v != null) onTyped(v);
            },
          ),
        ),
        IconButton(
          tooltip: downTooltip,
          iconSize: 36,
          icon: const Icon(Icons.keyboard_arrow_down),
          onPressed: onDown,
        ),
      ],
    );
  }
}

// No deja escribir un número mayor que [max] (23 para horas, 59 para minutos).
class _MaxValueFormatter extends TextInputFormatter {
  final int max;

  const _MaxValueFormatter(this.max);

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue,
      TextEditingValue newValue,
      ) {
    if (newValue.text.isEmpty) return newValue;
    final v = int.tryParse(newValue.text);
    return (v != null && v <= max) ? newValue : oldValue;
  }
}

// endregion

// region ARASAAC

// Un pictograma de ARASAAC.
class Picto {
  final int id;

  // Palabra que lo describe (vacía si solo se conoce el id).
  final String label;

  const Picto(this.id, this.label);

  // Para pictogramas que vienen de la API propia, donde solo se guarda el id.
  factory Picto.fromId(int id) => Picto(id, '');

  String get url => 'https://static.arasaac.org/pictograms/$id/${id}_300.png';
}

// Acceso a la API pública de ARASAAC (https://api.arasaac.org).
class Arasaac {
  static const _base = 'https://api.arasaac.org/v1/pictograms/es';

  // Palabras de uso diario. De cada una se coge el primer pictograma, así
  // el teclado arranca con bastantes más de 15 sin fijar ids a mano.
  static const _basicWords = [
    'comer',
    'beber',
    'jugar',
    'colegio',
    'baño',
    'casa',
    'dormir',
    'leer',
    'pintar',
    'música',
    'patio',
    'ducha',
    'vestirse',
    'desayuno',
    'comida',
    'merienda',
    'cena',
    'lavarse las manos',
    'pasear',
    'ordenador',
    'amigos',
    'familia',
  ];

  static List<Picto>? _basicsCache;

  // Pictogramas iniciales del teclado (se piden una vez y se guardan).
  static Future<List<Picto>> basics() async {
    final cached = _basicsCache;
    if (cached != null) return cached;

    final results = await Future.wait(
      _basicWords.map((word) async {
        try {
          final found = await search(word, limit: 1);
          return found.isEmpty ? null : found.first;
        } catch (_) {
          return null;
        }
      }),
    );

    // Sin repetidos.
    final seen = <int>{};
    final list = <Picto>[
      for (final p in results)
        if (p != null && seen.add(p.id)) p,
    ];
    if (list.isEmpty) {
      throw Exception('No he podido cargar los pictogramas.');
    }
    return _basicsCache = list;
  }

  // Busca pictogramas por palabra, en español.
  static Future<List<Picto>> search(String text, {int limit = 30}) async {
    final uri = Uri.parse('$_base/search/${Uri.encodeComponent(text)}');
    final res = await http.get(uri).timeout(const Duration(seconds: 10));

    // ARASAAC responde 404 cuando no hay resultados.
    if (res.statusCode == 404) return [];
    if (res.statusCode != 200) {
      throw Exception('ARASAAC respondió ${res.statusCode}');
    }

    final data = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
    return data.take(limit).map((item) {
      final map = item as Map<String, dynamic>;
      final keywords = map['keywords'] as List<dynamic>?;
      final label = (keywords != null && keywords.isNotEmpty)
          ? ((keywords.first as Map<String, dynamic>)['keyword'] ?? text)
          : text;
      return Picto(map['_id'] as int, label.toString());
    }).toList();
  }
}

// endregion

// region Campo con pictogramas

// Campo que, al pulsarlo, abre un teclado de pictogramas ARASAAC. Los
// pictogramas elegidos y el texto se ven juntos dentro del mismo marco.
// Se puede rellenar con texto, con pictogramas o con ambos.
//
// - Pulsar el marco: abre el teclado de pictogramas.
// - Botón "ABC" (dentro del teclado): teclado normal para escribir texto.
class _PictoTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final List<Picto> pictos;
  final ValueChanged<List<Picto>> onPictosChanged;
  final int maxLines;

  const _PictoTextField({
    required this.controller,
    required this.label,
    required this.pictos,
    required this.onPictosChanged,
    this.maxLines = 1,
  });

  @override
  State<_PictoTextField> createState() => _PictoTextFieldState();
}

class _PictoTextFieldState extends State<_PictoTextField> {
  final _focus = FocusNode();

  // true = se está escribiendo con el teclado normal.
  bool _textMode = false;

  @override
  void initState() {
    super.initState();
    // Si cambia el texto, se redibuja el marco.
    widget.controller.addListener(_refresh);
    // Al salir del campo, la próxima pulsación vuelve a abrir pictogramas.
    _focus.addListener(() {
      if (!_focus.hasFocus && _textMode) setState(() => _textMode = false);
    });
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    _focus.dispose();
    super.dispose();
  }

  Future<void> _openPictos() async {
    FocusScope.of(context).unfocus();
    final wantsText = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PictoKeyboard(
        initial: widget.pictos,
        onChanged: widget.onPictosChanged,
      ),
    );
    if (wantsText == true && mounted) {
      setState(() => _textMode = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  void _removeAt(int index) {
    final list = List<Picto>.of(widget.pictos)..removeAt(index);
    widget.onPictosChanged(list);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasText = widget.controller.text.isNotEmpty;
    final hasContent = hasText || widget.pictos.isNotEmpty;

    return Semantics(
      label: widget.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        // En modo texto, el toque lo gestiona el propio TextField.
        onTap: _textMode ? null : _openPictos,
        child: InputDecorator(
          isFocused: _textMode,
          isEmpty: !hasContent && !_textMode,
          decoration: InputDecoration(
            labelText: widget.label,
            suffixIcon: IconButton(
              tooltip: 'Abrir pictogramas',
              icon: const Icon(Icons.image_search),
              onPressed: _openPictos,
            ),
          ),
          // Pictogramas y texto juntos, dentro del marco.
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < widget.pictos.length; i++)
                _SelectedPicto(
                  picto: widget.pictos[i],
                  size: 48,
                  onRemove: () => _removeAt(i),
                ),
              if (_textMode)
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    maxLines: widget.maxLines,
                    textCapitalization: TextCapitalization.sentences,
                    style: theme.textTheme.bodyLarge,
                    decoration: const InputDecoration.collapsed(hintText: ''),
                  ),
                )
              else if (hasText)
                Text(widget.controller.text, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
      ),
    );
  }
}

// Pictograma ya elegido, con una "x" para quitarlo.
class _SelectedPicto extends StatelessWidget {
  final Picto picto;
  final VoidCallback onRemove;
  final double size;

  const _SelectedPicto({
    required this.picto,
    required this.onRemove,
    this.size = 72,
  });

  @override
  Widget build(BuildContext context) {
    final name = picto.label.isEmpty ? 'pictograma' : picto.label;
    return Semantics(
      button: true,
      label: 'Quitar $name',
      excludeSemantics: true,
      child: InkWell(
        onTap: onRemove,
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            PictoImage(picto: picto, size: size),
            Positioned(
              top: -6,
              right: -6,
              child: CircleAvatar(
                radius: 11,
                backgroundColor: Theme.of(context).colorScheme.errorContainer,
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// endregion

// region Teclado de pictogramas

class _PictoKeyboard extends StatefulWidget {
  final List<Picto> initial;
  final ValueChanged<List<Picto>> onChanged;

  const _PictoKeyboard({required this.initial, required this.onChanged});

  @override
  State<_PictoKeyboard> createState() => _PictoKeyboardState();
}

class _PictoKeyboardState extends State<_PictoKeyboard> {
  final _search = TextEditingController();
  Timer? _debounce;

  late List<Picto> _selected = List.of(widget.initial);
  List<Picto> _results = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  // Sin texto: pictogramas básicos. Con texto: búsqueda en ARASAAC.
  Future<void> _load(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final found = query.isEmpty
          ? await Arasaac.basics()
          : await Arasaac.search(query);
      // Si mientras tanto se escribió otra cosa, se descarta esta respuesta.
      if (!mounted || _search.text.trim() != query) return;
      setState(() {
        _results = found;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Error al cargar pictogramas: $e');
      if (!mounted) return;
      setState(() {
        _error = 'No he podido cargar los pictogramas. Revisa la conexión.';
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
          () => _load(value.trim()),
    );
  }

  void _add(Picto p) {
    setState(() => _selected = [..._selected, p]);
    widget.onChanged(List.of(_selected));
  }

  void _removeAt(int index) {
    setState(() => _selected = List.of(_selected)..removeAt(index));
    widget.onChanged(List.of(_selected));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final height = (media.size.height - media.viewInsets.bottom) * 0.85;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabecera.
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Pictogramas',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    icon: const Icon(Icons.keyboard),
                    label: const Text('ABC'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Listo'),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Lo elegido hasta ahora.
              if (_selected.isNotEmpty) ...[
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _selected.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => _SelectedPicto(
                      picto: _selected[i],
                      onRemove: () => _removeAt(i),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Búsqueda.
              TextField(
                controller: _search,
                onChanged: _onSearchChanged,
                onSubmitted: (v) => _load(v.trim()),
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Buscar pictograma',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 12),

              // Rejilla.
              Expanded(child: _buildGrid(theme)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGrid(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _load(_search.text.trim()),
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }
    if (_results.isEmpty) {
      return const Center(child: Text('No hay pictogramas para esa palabra.'));
    }

    return GridView.builder(
      itemCount: _results.length,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 110,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.85,
      ),
      itemBuilder: (_, i) {
        final p = _results[i];
        return Semantics(
          button: true,
          label: 'Añadir ${p.label}',
          excludeSemantics: true,
          child: InkWell(
            onTap: () => _add(p),
            borderRadius: BorderRadius.circular(12),
            child: Ink(
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(6),
              child: Column(
                children: [
                  Expanded(child: PictoImage(picto: p)),
                  const SizedBox(height: 4),
                  Text(
                    p.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// Imagen de un pictograma, con indicador de carga y aviso si falla. Es
// pública para poder usarla también en la tarjeta de actividad.
class PictoImage extends StatelessWidget {
  final Picto picto;
  final double? size;

  const PictoImage({super.key, required this.picto, this.size});

  @override
  Widget build(BuildContext context) {
    return Image.network(
      picto.url,
      width: size,
      height: size,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      errorBuilder: (_, __, ___) => Icon(
        Icons.broken_image_outlined,
        size: size,
      ),
    );
  }
}

// endregion
