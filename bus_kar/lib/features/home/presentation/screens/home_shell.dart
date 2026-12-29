// lib/features/home/presentation/screens/home_shell.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bus_kar/core/providers/app_startup_provider.dart';
import 'package:bus_kar/core/widgets/snackbar_helpers.dart';

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const routesName = 'routes';
  static const routesPath = '/routes';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(appStartupProvider).user;
    final items = [
      _HomeItem(
        icon: Icons.route_outlined,
        label: 'Routes',
        path: routesPath,
      ),
      _HomeItem(
        icon: Icons.compare_arrows_outlined,
        label: 'Planner',
        path: '/planner',
      ),
      _HomeItem(
        icon: Icons.person_outline,
        label: 'Profile',
        path: '/profile',
      ),
      _HomeItem(
        icon: Icons.settings_outlined,
        label: 'Settings',
        path: '/settings',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text('Good Evening ${user?.name.split(' ').first ?? ''}'.trim()),
        actions: [
          IconButton(
            onPressed: () {
              showInfoSnackBar(context, message: 'Notifications coming soon.');
            },
            icon: const Icon(Icons.notifications_none),
          ),
        ],
      ),
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) => navigationShell.goBranch(index),
        destinations: items
            .map(
              (item) => NavigationDestination(
                icon: Icon(item.icon),
                label: item.label,
              ),
            )
            .toList(growable: false),
      ),
    );
  }
}

class _HomeItem {
  const _HomeItem({required this.icon, required this.label, required this.path});

  final IconData icon;
  final String label;
  final String path;
}


