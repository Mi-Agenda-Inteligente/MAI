import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api/api_client.dart';
import 'models/accessibility_personalization_options.dart';
import 'router.dart';
import 'state/session.dart';
import 'theme/app_themes.dart';
import 'theme/theme_controller.dart';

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

  // Cada vez que cambia la sesión (entrar o salir), se ponen el tamaño de letra
  // y el tema de color del alumno que ha entrado. Para el personal, o sin
  // sesión, vuelven al tamaño normal y al tema por defecto.
  void _applyUserTheme() {
    final scale = _session.largeText ? largeTextScale : 1.0;
    if (_theme.textScale != scale) _theme.setTextScale(scale);

    final seed = themeById(_session.themeId).seed;
    if (_theme.seed != seed) _theme.setSeed(seed);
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