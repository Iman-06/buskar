// lib/features/settings/presentation/screens/settings_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bus_kar/core/theme/app_theme.dart';
import 'package:bus_kar/core/widgets/ui_constants.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const routeName = 'settings';
  static const routePath = '/settings';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appThemeProvider).mode;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: kHorizontalPadding, vertical: 24),
      children: [
        Text('Preferences', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 24),
        ListTile(
          leading: const Icon(Icons.brightness_auto_outlined),
          title: const Text('Theme'),
          subtitle: Text(
            themeMode == ThemeMode.system
                ? 'Follows your phone\'s system appearance (light/dark mode)'
                : themeMode == ThemeMode.dark
                    ? 'Always use dark theme'
                    : 'Always use light theme',
          ),
          trailing: Icon(
            themeMode == ThemeMode.system
                ? Icons.brightness_auto
                : themeMode == ThemeMode.dark
                    ? Icons.dark_mode
                    : Icons.light_mode,
          ),
          onTap: () {
            // Cycle through: system -> light -> dark -> system
            final currentMode = themeMode;
            final nextMode = currentMode == ThemeMode.system
                ? ThemeMode.light
                : currentMode == ThemeMode.light
                    ? ThemeMode.dark
                    : ThemeMode.system;
            ref.read(appThemeProvider.notifier).setTheme(nextMode);
          },
        ),
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('App version'),
          subtitle: const Text('Current version: 1.0.0-alpha (Early access release)'),
        ),
      ],
    );
  }
}


