// lib/core/theme/app_theme.dart
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppThemeState {
  const AppThemeState({required this.mode, required this.lightTheme, required this.darkTheme});

  final ThemeMode mode;
  final ThemeData lightTheme;
  final ThemeData darkTheme;

  AppThemeState copyWith({ThemeMode? mode}) {
    return AppThemeState(
      mode: mode ?? this.mode,
      lightTheme: lightTheme,
      darkTheme: darkTheme,
    );
  }
}

class AppThemeController extends StateNotifier<AppThemeState> {
  AppThemeController()
      : super(
          AppThemeState(
            mode: ThemeMode.system,
            lightTheme: FlexThemeData.light(
              colors: _brandScheme,
              fontFamily: 'Roboto',
              visualDensity: VisualDensity.adaptivePlatformDensity,
              appBarStyle: FlexAppBarStyle.material,
              useMaterial3: true,
            ),
            darkTheme: FlexThemeData.dark(
              colors: _brandScheme,
              fontFamily: 'Roboto',
              visualDensity: VisualDensity.adaptivePlatformDensity,
              appBarStyle: FlexAppBarStyle.surface,
              useMaterial3: true,
            ),
          ),
        );

  static const FlexSchemeColor _brandScheme = FlexSchemeColor(
    primary: Color(0xFFCC2B2B),
    primaryContainer: Color(0xFFFF6F61),
    secondary: Color(0xFF3E8E7E),
    secondaryContainer: Color(0xFFA0D9C4),
    tertiary: Color(0xFF3F3D56),
  );

  void setTheme(ThemeMode mode) {
    state = state.copyWith(mode: mode);
  }

  void toggleTheme() {
    if (state.mode == ThemeMode.light) {
      setTheme(ThemeMode.dark);
    } else {
      setTheme(ThemeMode.light);
    }
  }
}

final appThemeProvider = StateNotifierProvider<AppThemeController, AppThemeState>((ref) {
  return AppThemeController();
});

