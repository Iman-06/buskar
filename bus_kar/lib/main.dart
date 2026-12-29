import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/providers/app_startup_provider.dart';

Future<void> main() async {
  // Run everything in the same zone to avoid zone mismatch
  runZonedGuarded(
    () async {
      // Initialize bindings and environment inside the zone
      WidgetsFlutterBinding.ensureInitialized();
      await _initialiseEnvironment();

      final container = ProviderContainer();

      FlutterError.onError = (details) {
        FlutterError.presentError(details);
        _log('FlutterError', error: details.exception, stackTrace: details.stack);
      };

      // Trigger application bootstrap before the widget tree renders.
      container.read(appStartupProvider);

      runApp(
        UncontrolledProviderScope(
          container: container,
          child: const BusKarApp(),
        ),
      );
    },
    (error, stackTrace) => _log('Uncaught zone exception', error: error, stackTrace: stackTrace),
  );
}

Future<void> _initialiseEnvironment() async {
  try {
    await dotenv.load(fileName: '.env');
    _log('Environment loaded');
  } catch (error, stackTrace) {
    _log(
      '.env load failed – falling back to defaults',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

void _log(
    String message, {
      Object? error,
      StackTrace? stackTrace,
    }) {
  final buffer = StringBuffer('[BusKar] $message');
  if (error != null) {
    buffer.write(' | error: $error');
  }
  debugPrint(buffer.toString());
  if (stackTrace != null && kDebugMode) {
    debugPrint(stackTrace.toString());
  }
}
