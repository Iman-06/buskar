// lib/features/routes/presentation/screens/route_list_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bus_kar/core/widgets/async_value_widget.dart';
import 'package:bus_kar/core/widgets/ui_constants.dart';
import 'package:bus_kar/features/home/presentation/widgets/quick_action_card.dart';
import 'package:bus_kar/features/home/presentation/widgets/system_filter_chip.dart';
import 'package:bus_kar/features/routes/application/routes_providers.dart';
import 'package:bus_kar/features/routes/presentation/screens/route_detail_screen.dart';
import 'package:bus_kar/features/routes/presentation/widgets/route_card.dart';

class RouteListScreen extends ConsumerWidget {
  const RouteListScreen({super.key});

  static const routeName = 'route_list';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routesAsync = ref.watch(routesFutureProvider);
    final selectedCategory = ref.watch(routeCategoryProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(routesFutureProvider);
      },
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: kHorizontalPadding, vertical: 24),
        children: [
          // Filters at the top
          _SystemFilterBar(
            selected: selectedCategory,
            onSelected: (category) => ref.read(routeCategoryProvider.notifier).state = category,
          ),
          const SizedBox(height: 24),
          // Plan Journey and Nearby Station cards
          SizedBox(
            height: 120,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: const [
                QuickActionCard(
                  title: 'Plan Journey',
                  description: 'Build a complete trip with transfers.',
                  icon: Icons.directions_outlined,
                  routePath: '/planner',
                ),
                QuickActionCard(
                  title: 'Nearby Stations',
                  description: 'Find the closest boarding points.',
                  icon: Icons.location_searching_outlined,
                  routePath: '/nearby-stops',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Routes list
          AsyncValueWidget(
            value: routesAsync,
            loadingIndicator: const _RouteListSkeleton(),
            builder: (routes) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Available routes',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                ...routes.map(
                  (route) => Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: RouteCard(
                      route: route,
                      onTap: () => context.goNamed(
                        RouteDetailScreen.routeName,
                        pathParameters: {'id': route.id},
                        extra: route,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


class _SystemFilterBar extends StatelessWidget {
  const _SystemFilterBar({required this.selected, required this.onSelected});

  final RouteCategory selected;
  final ValueChanged<RouteCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemBuilder: (context, index) {
          final category = RouteCategory.values[index];
          return SystemFilterChip(
            label: category.label,
            selected: category == selected,
            onSelected: () => onSelected(category),
          );
        },
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemCount: RouteCategory.values.length,
      ),
    );
  }
}


class _RouteListSkeleton extends StatelessWidget {
  const _RouteListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        4,
        (index) => Container(
          margin: const EdgeInsets.only(bottom: 16),
          height: 160,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(kCardRadius),
          ),
        ),
      ),
    );
  }
}


