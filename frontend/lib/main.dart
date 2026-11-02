import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api/api_client.dart';
import 'router.dart';
import 'state/session.dart';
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