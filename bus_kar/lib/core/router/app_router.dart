import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/home/presentation/screens/home_shell.dart';
import '../../features/onboarding/presentation/splash_screen.dart';
import '../../features/planner/presentation/screens/journey_planner_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/routes/presentation/screens/nearby_stops_screen.dart';
import '../../features/routes/presentation/screens/route_detail_screen.dart';
import '../../features/routes/presentation/screens/route_list_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../providers/app_startup_provider.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: SplashScreen.routePath,
    routes: [
      GoRoute(
        path: SplashScreen.routePath,
        name: SplashScreen.routeName,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: LoginScreen.routePath,
        name: LoginScreen.routeName,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: RegisterScreen.routePath,
        name: RegisterScreen.routeName,
        builder: (context, state) => const RegisterScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => HomeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: HomeShell.routesPath,
                name: HomeShell.routesName,
                builder: (context, state) => const RouteListScreen(),
                routes: [
                  GoRoute(
                    path: RouteDetailScreen.subPath,
                    name: RouteDetailScreen.routeName,
                    builder: (context, state) {
                      final routeId = state.pathParameters['id'] ?? '';
                      return RouteDetailScreen(routeId: routeId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: JourneyPlannerScreen.routePath,
                name: JourneyPlannerScreen.routeName,
                builder: (context, state) => const JourneyPlannerScreen(),
              ),
              GoRoute(
                path: NearbyStopsScreen.routePath,
                name: NearbyStopsScreen.routeName,
                builder: (context, state) => const NearbyStopsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: ProfileScreen.routePath,
                name: ProfileScreen.routeName,
                builder: (context, state) => const ProfileScreen(),
                routes: [
                  GoRoute(
                    path: 'favorites',
                    name: 'profile_favorites',
                    builder: (context, state) => const ProfileScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: SettingsScreen.routePath,
                name: SettingsScreen.routeName,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
    redirect: (context, state) {
      final startup = ref.read(appStartupProvider);
      final isAuthorised = startup.authState.maybeWhen(
        authenticated: (_) => true,
        orElse: () => false,
      );
      final isLoading = startup.isLoading;
      final loggingIn = state.matchedLocation == LoginScreen.routePath || state.matchedLocation == RegisterScreen.routePath;
      final isOnSplash = state.matchedLocation == SplashScreen.routePath;

      // If still loading and on splash, stay on splash
      if (isLoading && isOnSplash) return null;
      
      // If not loading anymore but still on splash, redirect
      if (!isLoading && isOnSplash) {
        if (isAuthorised) {
          return HomeShell.routesPath;
        } else {
          return LoginScreen.routePath;
        }
      }

      // If loading but not on splash, allow navigation (prevents blocking)
      if (isLoading && !isOnSplash) return null;

      if (!isAuthorised && !loggingIn && !isOnSplash) {
        return LoginScreen.routePath;
      }

      if (isAuthorised && (state.matchedLocation == LoginScreen.routePath || state.matchedLocation == RegisterScreen.routePath)) {
        return HomeShell.routesPath;
      }

      return null;
    },
    refreshListenable: GoRouterRefreshStream(ref.watch(appStartupProvider.notifier).authStateStream),
    debugLogDiagnostics: true,
  );
});

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
