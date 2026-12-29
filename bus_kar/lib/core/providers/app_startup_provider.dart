import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/auth_tokens.dart';
import '../../data/models/user.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/local_storage_service.dart';

final appStartupProvider = StateNotifierProvider<AppStartupNotifier, AppStartupState>((ref) {
  final authService = ref.watch(authServiceProvider);
  final storage = ref.watch(localStorageServiceProvider);
  return AppStartupNotifier(authService: authService, localStorageService: storage);
});

class AppStartupNotifier extends StateNotifier<AppStartupState> {
  AppStartupNotifier({required this.authService, required this.localStorageService})
      : super(AppStartupState.initial());

  final AuthService authService;
  final LocalStorageService localStorageService;

  final _controller = StreamController<AuthTokens?>.broadcast();

  Stream<AuthTokens?> get authStateStream => _controller.stream;

  Future<void> initialise() async {
    // Prevent double initialization
    if (state.isLoading && state.status != AuthStatus.unknown) {
      debugPrint('[AppStartup] Already initializing, skipping...');
      return;
    }
    
    state = state.copyWith(isLoading: true);
    
    // Add overall timeout to prevent infinite loading
    try {
      await _initialiseWithTimeout();
    } catch (error, stackTrace) {
      debugPrint('[AppStartup] Fatal initialization error: $error');
      debugPrint('[AppStartup] Stack trace: $stackTrace');
      // Ensure we always set isLoading to false, even on unexpected errors
      state = state.copyWith(
        isLoading: false,
        status: AuthStatus.unauthenticated,
        lastError: error.toString(),
      );
      _controller.add(null);
    }
  }

  Future<void> _initialiseWithTimeout() async {
    try {
      // Wrap entire initialization in timeout
      await Future.any([
        _performInitialization(),
        Future.delayed(const Duration(seconds: 15), () {
          throw TimeoutException('Initialization timed out after 15 seconds');
        }),
      ]);
    } on TimeoutException {
      debugPrint('[AppStartup] Initialization timed out, clearing tokens and proceeding');
      await localStorageService.clear();
      state = state.copyWith(
        isLoading: false,
        status: AuthStatus.unauthenticated,
        lastError: 'Connection timeout. Please check your network.',
      );
      _controller.add(null);
    }
  }

  Future<void> _performInitialization() async {
    debugPrint('[AppStartup] Starting initialization...');
    await localStorageService.init();
    final storedTokens = await localStorageService.readTokens();
    
    if (storedTokens != null) {
      debugPrint('[AppStartup] Found stored tokens, fetching profile...');
      try {
        // Add timeout to prevent hanging
        final profile = await authService.getProfile(storedTokens.accessToken)
            .timeout(
              const Duration(seconds: 8),
              onTimeout: () {
                debugPrint('[AppStartup] Profile fetch timed out');
                throw TimeoutException('Profile fetch timed out');
              },
            );
        state = state.copyWith(
          isLoading: false,
          status: AuthStatus.authenticated,
          user: profile,
          tokens: storedTokens,
        );
        debugPrint('[AppStartup] Initialization complete - authenticated');
        _controller.add(storedTokens);
      } catch (error) {
        debugPrint('[AppStartup] Error fetching profile: $error');
        // Check if it's an authentication error (401)
        final isAuthError = error.toString().contains('401') || 
                           error.toString().contains('Unauthorized') ||
                           error.toString().contains('Invalid token');
        
        if (isAuthError) {
          debugPrint('[AppStartup] Authentication error, clearing invalid tokens');
          await localStorageService.clear();
        }
        
        // Clear tokens on any error and proceed as unauthenticated
        state = state.copyWith(
          isLoading: false,
          status: AuthStatus.unauthenticated,
          lastError: isAuthError ? 'Session expired. Please login again.' : 'Failed to verify session.',
        );
        _controller.add(null);
      }
    } else {
      state = state.copyWith(isLoading: false, status: AuthStatus.unauthenticated);
      debugPrint('[AppStartup] Initialization complete - unauthenticated');
      _controller.add(null);
    }
  }

  Future<void> logIn({required String email, required String password}) async {
    state = state.copyWith(isLoading: true, lastError: null);
    try {
      final tokens = await authService.login(email: email, password: password);
      await localStorageService.saveTokens(tokens);
      final profile = await authService.getProfile(tokens.accessToken);
      state = state.copyWith(
        isLoading: false,
        status: AuthStatus.authenticated,
        user: profile,
        tokens: tokens,
      );
      _controller.add(tokens);
    } catch (error) {
      state = state.copyWith(isLoading: false, lastError: error.toString());
      _controller.add(null);
      rethrow;
    }
  }

  Future<void> logOut() async {
    await localStorageService.clear();
    state = AppStartupState.initial().copyWith(status: AuthStatus.unauthenticated);
    _controller.add(null);
  }

  Future<void> refreshProfile() async {
    final tokens = state.tokens;
    if (tokens == null) return;
    try {
      final refreshed = await authService.refresh(refreshToken: tokens.refreshToken);
      await localStorageService.saveTokens(refreshed);
      final profile = await authService.getProfile(refreshed.accessToken);
      state = state.copyWith(user: profile, tokens: refreshed);
      _controller.add(refreshed);
    } catch (error) {
      await logOut();
    }
  }

  Future<void> toggleFavorite(String routeId) async {
    final user = state.user;
    final tokens = state.tokens;
    if (user == null || tokens == null) return;
    
    final currentFavorites = List<String>.from(user.favorites ?? []);
    if (currentFavorites.contains(routeId)) {
      currentFavorites.remove(routeId);
    } else {
      currentFavorites.add(routeId);
    }
    
    // Update local state immediately for UI responsiveness
    final updatedUser = user.copyWith(favorites: currentFavorites);
    state = state.copyWith(user: updatedUser);
    
    // Save to backend
    try {
      final savedUser = await authService.updateProfile(
        accessToken: tokens.accessToken,
        data: {'favorites': currentFavorites},
      );
      state = state.copyWith(user: savedUser);
      debugPrint('[AppStartup] Favorites saved to backend');
    } catch (e) {
      debugPrint('[AppStartup] Error saving favorites: $e');
      // Revert on error
      state = state.copyWith(user: user);
      rethrow;
    }
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }
}

enum AuthStatus { unknown, authenticated, unauthenticated }

class AppStartupState {
  const AppStartupState({
    required this.isLoading,
    required this.status,
    this.user,
    this.tokens,
    this.lastError,
  });

  factory AppStartupState.initial() => const AppStartupState(
        isLoading: true,
        status: AuthStatus.unknown,
      );

  final bool isLoading;
  final AuthStatus status;
  final UserProfile? user;
  final AuthTokens? tokens;
  final String? lastError;

  AuthState get authState {
    switch (status) {
      case AuthStatus.authenticated:
        return AuthState.authenticated(user);
      case AuthStatus.unauthenticated:
        return const AuthState.unauthenticated();
      case AuthStatus.unknown:
        return const AuthState.unknown();
    }
  }

  AppStartupState copyWith({
    bool? isLoading,
    AuthStatus? status,
    UserProfile? user,
    AuthTokens? tokens,
    String? lastError,
  }) {
    return AppStartupState(
      isLoading: isLoading ?? this.isLoading,
      status: status ?? this.status,
      user: user ?? this.user,
      tokens: tokens ?? this.tokens,
      lastError: lastError ?? this.lastError,
    );
  }
}

class AuthState {
  const AuthState._();

  const factory AuthState.unknown() = _UnknownAuthState;
  const factory AuthState.authenticated(UserProfile? user) = _AuthenticatedAuthState;
  const factory AuthState.unauthenticated() = _UnauthenticatedAuthState;

  T maybeWhen<T>({
    T Function()? unknown,
    T Function(UserProfile? user)? authenticated,
    T Function()? unauthenticated,
    required T Function() orElse,
  }) {
    final self = this;
    switch (self) {
      case _UnknownAuthState():
        return unknown?.call() ?? orElse();
      case _AuthenticatedAuthState(:final user):
        return authenticated?.call(user) ?? orElse();
      case _UnauthenticatedAuthState():
        return unauthenticated?.call() ?? orElse();
    }
    return orElse();
  }
}

class _UnknownAuthState extends AuthState {
  const _UnknownAuthState() : super._();
}

class _AuthenticatedAuthState extends AuthState {
  const _AuthenticatedAuthState(this.user) : super._();

  final UserProfile? user;
}

class _UnauthenticatedAuthState extends AuthState {
  const _UnauthenticatedAuthState() : super._();
}
