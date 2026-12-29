// lib/data/services/auth_service.dart
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../models/auth_tokens.dart';
import '../models/user.dart';
import 'api_client.dart';

class AuthService {
  AuthService({required this.client, required this.config});

  final Dio client;
  final AppConfig config;

  final _mock = _MockAuthBackend();

  Future<AuthTokens> login({required String email, required String password}) async {
    if (config.useMockData) {
      return _mock.login(email: email, password: password);
    }
    final response = await client.post<Map<String, dynamic>>(
      '/auth/login',
      data: {
        'email': email,
        'password': password,
      },
    );
    return AuthTokens.fromJson(response.data ?? <String, dynamic>{});
  }

  Future<UserProfile> register({required String name, required String email, required String password}) async {
    if (config.useMockData) {
      return _mock.register(name: name, email: email, password: password);
    }
    final response = await client.post<Map<String, dynamic>>(
      '/auth/register',
      data: {
        'name': name,
        'email': email,
        'password': password,
      },
    );
    return UserProfile.fromJson(response.data ?? <String, dynamic>{});
  }

  Future<AuthTokens> refresh({required String refreshToken}) async {
    if (config.useMockData) {
      return _mock.refresh(refreshToken: refreshToken);
    }
    final response = await client.post<Map<String, dynamic>>(
      '/auth/refresh',
      data: {
        'refresh_token': refreshToken,
      },
    );
    return AuthTokens.fromJson(response.data ?? <String, dynamic>{});
  }

  Future<UserProfile> getProfile(String accessToken) async {
    if (config.useMockData) {
      return _mock.getProfile(accessToken);
    }
    try {
      final response = await client.get<Map<String, dynamic>>(
        '/user/me',
        options: Options(
          headers: {'Authorization': 'Bearer $accessToken'},
          receiveTimeout: const Duration(seconds: 8),
          sendTimeout: const Duration(seconds: 8),
        ),
      );
      return UserProfile.fromJson(response.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      // Re-throw with more context
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        throw TimeoutException('Connection timeout: ${e.message}');
      } else if (e.response?.statusCode == 401) {
        throw Exception('Unauthorized: Invalid or expired token');
      } else if (e.type == DioExceptionType.connectionError) {
        throw Exception('Connection error: Unable to reach server');
      }
      rethrow;
    }
  }

  Future<UserProfile> updateProfile({required String accessToken, required Map<String, dynamic> data}) async {
    if (config.useMockData) {
      return _mock.updateProfile(data);
    }
    final response = await client.put<Map<String, dynamic>>(
      '/user/me',
      data: data,
      options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
    );
    return UserProfile.fromJson(response.data ?? <String, dynamic>{});
  }
}

class _MockAuthBackend {
  _MockAuthBackend();

  final List<UserProfile> _users = [
    const UserProfile(id: 1, name: 'Test User', email: 'test@example.com', favorites: ['FRT03']),
  ];

  AuthTokens login({required String email, required String password}) {
    final user = _users.firstWhere(
      (element) => element.email.toLowerCase() == email.toLowerCase(),
      orElse: () => throw DioException.badResponse(
        statusCode: 401,
        requestOptions: RequestOptions(path: '/auth/login'),
        response: Response(requestOptions: RequestOptions(path: '/auth/login'), statusCode: 401, data: {'detail': 'Invalid credentials'}),
      ),
    );
    return _issueTokens(user);
  }

  UserProfile register({required String name, required String email, required String password}) {
    final alreadyExists = _users.any((user) => user.email.toLowerCase() == email.toLowerCase());
    if (alreadyExists) {
      throw DioException.badResponse(
        statusCode: 409,
        requestOptions: RequestOptions(path: '/auth/register'),
        response: Response(requestOptions: RequestOptions(path: '/auth/register'), statusCode: 409, data: {'detail': 'Email already registered'}),
      );
    }
    final profile = UserProfile(id: _users.length + 1, name: name, email: email, favorites: const []);
    _users.add(profile);
    return profile;
  }

  AuthTokens refresh({required String refreshToken}) {
    final user = _users.firstWhere(
      (element) => refreshToken.contains(element.email),
      orElse: () => _users.first,
    );
    return _issueTokens(user);
  }

  UserProfile getProfile(String accessToken) {
    final email = accessToken.split('|').lastOrNull ?? _users.first.email;
    return _users.firstWhere((user) => user.email == email, orElse: () => _users.first);
  }

  UserProfile updateProfile(Map<String, dynamic> data) {
    final email = data['email']?.toString() ?? _users.first.email;
    final index = _users.indexWhere((element) => element.email == email);
    if (index == -1) return _users.first;
    final user = _users[index];
    final updated = user.copyWith(
      name: data['name']?.toString(),
      favorites: (data['favorites'] as List<dynamic>?)?.map((e) => e.toString()).toList(),
    );
    _users[index] = updated;
    return updated;
  }

  AuthTokens _issueTokens(UserProfile user) {
    final now = DateTime.now();
    return AuthTokens(
      accessToken: 'mock-access|${user.email}|${now.millisecondsSinceEpoch}',
      refreshToken: 'mock-refresh|${user.email}|${now.add(const Duration(days: 7)).millisecondsSinceEpoch}',
      expiresAt: now.add(const Duration(minutes: 30)),
    );
  }
}

extension on List<String> {
  String? get lastOrNull {
    if (isEmpty) return null;
    return last;
  }
}

final authServiceProvider = Provider<AuthService>((ref) {
  final dio = ref.watch(apiClientProvider);
  final config = ref.watch(appConfigProvider);
  return AuthService(client: dio, config: config);
});

