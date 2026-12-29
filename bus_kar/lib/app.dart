// lib/app.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

class BusKarApp extends ConsumerWidget {
  const BusKarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeState = ref.watch(appThemeProvider);

    return MaterialApp.router(
      title: 'BusKar',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: themeState.lightTheme,
      darkTheme: themeState.darkTheme,
      themeMode: themeState.mode,
    );
  }
}

