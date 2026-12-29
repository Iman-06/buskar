// lib/features/profile/presentation/screens/profile_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bus_kar/core/providers/app_startup_provider.dart';
import 'package:bus_kar/core/widgets/snackbar_helpers.dart';
import 'package:bus_kar/core/widgets/ui_constants.dart';
import 'package:bus_kar/features/auth/presentation/screens/login_screen.dart';
import 'package:bus_kar/features/routes/presentation/screens/route_detail_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  static const routeName = 'profile';
  static const routePath = '/profile';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final startup = ref.watch(appStartupProvider);
    final user = startup.user;
    if (user == null) {
      return const Center(child: Text('No profile loaded'));
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: kHorizontalPadding, vertical: 24),
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 40,
              backgroundColor: Theme.of(context).colorScheme.primary,
              child: Text(
                user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Theme.of(context).colorScheme.onPrimary),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(user.email),
                ],
              ),
            ),
            IconButton(
              onPressed: () => showInfoSnackBar(context, message: 'Profile editing will sync with backend soon.'),
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
        const SizedBox(height: 32),
        Text('Favourite routes', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        if ((user.favorites ?? []).isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No saved routes yet', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                const Text('Save routes from the details screen to access them quickly here.'),
              ],
            ),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: user.favorites!
                .map(
                  (code) => InkWell(
                    onTap: () {
                      // Navigate to route detail screen using the route code/id
                      context.goNamed(
                        RouteDetailScreen.routeName,
                        pathParameters: {'id': code},
                      );
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Chip(
                      avatar: const Icon(Icons.directions_bus, size: 18),
                      label: Text(code),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
        const SizedBox(height: 32),
        FilledButton.icon(
          onPressed: () async {
            await ref.read(appStartupProvider.notifier).logOut();
            if (context.mounted) {
              // Navigate to login screen after logout
              context.go(LoginScreen.routePath);
              showInfoSnackBar(context, message: 'Signed out successfully.');
            }
          },
          icon: const Icon(Icons.logout),
          label: const Text('Log out'),
        ),
      ],
    );
  }
}


