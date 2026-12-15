import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api/api_client.dart';
import 'models/accessibility_personalization_options.dart';
import 'router.dart';
import 'state/session.dart';
import 'theme/app_themes.dart';
import 'theme/theme_controller.dart';

// region Aplicación principal

void main() => runApp(const MaiApp());

class MaiApp extends StatefulWidget {
  const MaiApp({super.key});

  @override
  State<MaiApp> createState() => _MaiAppState();
}

class _MaiAppState extends State<MaiApp> {
  final _api = ApiClient();
  late final _session = Session(_api);
  final _theme = ThemeController();
  late final _router = buildRouter(_session);

  @override
  void initState() {
    super.initState();
    _session.addListener(_applyUserTheme);
  }

  @override
  void dispose() {
    _session.removeListener(_applyUserTheme);
    super.dispose();
  }

  // Cada vez que cambia la sesión (entrar o salir), se ponen el tamaño de letra,
  // las animaciones y el tema/contraste del alumno que ha entrado. Para el
  // personal, o sin sesión, vuelven a los valores por defecto.
  void _applyUserTheme() {
    final scale = _session.largeText ? largeTextScale : 1.0;
    if (_theme.textScale != scale) _theme.setTextScale(scale);

    final isStudent = _session.loggedIn && !_session.isStaff;
    final animations = !(isStudent && _session.lessStimuli);
    if (_theme.animations != animations) _theme.setAnimations(animations);

    final highContrast = isStudent && _session.highContrast;
    if (_theme.highContrast != highContrast) {
      _theme.setHighContrast(highContrast);
    }

    final option = themeById(_session.themeId, highContrast: highContrast);
    final nextScheme = isStudent
        ? schemeForTheme(option, highContrast: highContrast)
        : null;
    if (_theme.scheme != nextScheme) _theme.setScheme(nextScheme);
    if (_theme.seed != option.seed && nextScheme == null) {
      _theme.setSeed(option.seed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _session),
        ChangeNotifierProvider.value(value: _theme),
      ],
      child: Consumer<ThemeController>(
        builder: (context, theme, _) {
          return MaterialApp.router(
            title: 'MAI',
            debugShowCheckedModeBanner: false,
            theme: theme.theme,
            routerConfig: _router,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(theme.textScale),
                  disableAnimations: !theme.animations,
                ),
                child: child!,
              );
            },
          );
        },
      ),
    );
  }
}

// endregion