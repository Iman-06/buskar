// lib/data/services/local_storage_service.dart
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_tokens.dart';

class LocalStorageService {
  LocalStorageService();

  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';
  static const _expiresAtKey = 'expires_at';

  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  Future<void> saveTokens(AuthTokens tokens) async {
    final prefs = _prefs;
    if (prefs == null) {
      throw StateError('SharedPreferences not initialised');
    }
    await Future.wait([
      prefs.setString(_accessTokenKey, tokens.accessToken),
      prefs.setString(_refreshTokenKey, tokens.refreshToken),
      prefs.setString(_expiresAtKey, tokens.expiresAt.toIso8601String()),
    ]);
  }

  Future<AuthTokens?> readTokens() async {
    final prefs = _prefs;
    if (prefs == null) {
      throw StateError('SharedPreferences not initialised');
    }
    final access = prefs.getString(_accessTokenKey);
    final refresh = prefs.getString(_refreshTokenKey);
    final expires = prefs.getString(_expiresAtKey);
    if (access == null || refresh == null || expires == null) {
      return null;
    }
    return AuthTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: DateTime.tryParse(expires) ?? DateTime.now().add(const Duration(minutes: 15)),
    );
  }

  Future<void> clear() async {
    final prefs = _prefs;
    if (prefs == null) {
      if (kDebugMode) {
        debugPrint('SharedPreferences not initialised when calling clear');
      }
      return;
    }
    await Future.wait([
      prefs.remove(_accessTokenKey),
      prefs.remove(_refreshTokenKey),
      prefs.remove(_expiresAtKey),
    ]);
  }
}

final localStorageServiceProvider = Provider<LocalStorageService>((ref) {
  return LocalStorageService();
});

