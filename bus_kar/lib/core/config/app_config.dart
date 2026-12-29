// lib/core/config/app_config.dart
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.useMockData,
    this.googleMapsApiKey,
  });

  final String apiBaseUrl;
  final bool useMockData;
  final String? googleMapsApiKey;
}

final appConfigProvider = Provider<AppConfig>((ref) {
  String baseUrl;
  bool useMockData;
  String? googleMapsApiKey;
  
  try {
    baseUrl = dotenv.env['API_BASE_URL'] ?? 'http://localhost:8000';
    useMockData = (dotenv.env['USE_MOCK_DATA'] ?? 'true').toLowerCase() == 'true';
    googleMapsApiKey = dotenv.env['GOOGLE_MAPS_API_KEY'];
  } catch (e) {
    // Fallback if dotenv is not initialized
    baseUrl = 'http://localhost:8000';
    useMockData = true;
    googleMapsApiKey = null;
  }
  
  // Replace localhost/127.0.0.1 with Android emulator host address
  if (!kIsWeb && Platform.isAndroid) {
    baseUrl = baseUrl.replaceAll('localhost', '10.0.2.2');
    baseUrl = baseUrl.replaceAll('127.0.0.1', '10.0.2.2');
  }
  
  return AppConfig(
    apiBaseUrl: baseUrl,
    useMockData: useMockData,
    googleMapsApiKey: googleMapsApiKey,
  );
});

