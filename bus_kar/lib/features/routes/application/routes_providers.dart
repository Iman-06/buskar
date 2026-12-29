// lib/features/routes/application/routes_providers.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bus_kar/data/models/transit_models.dart';
import 'package:bus_kar/data/services/routes_service.dart';

enum RouteCategory { all, feeder, metro, orangeLine }

extension RouteCategoryX on RouteCategory {
  String get label {
    switch (this) {
      case RouteCategory.all:
        return 'All';
      case RouteCategory.feeder:
        return 'Speedo Bus';
      case RouteCategory.metro:
        return 'Metro Bus';
      case RouteCategory.orangeLine:
        return 'Orange Line';
    }
  }

  String? get systemParam {
    switch (this) {
      case RouteCategory.all:
        return null;
      case RouteCategory.feeder:
        return TransitSystem.feeder.name;
      case RouteCategory.metro:
        return TransitSystem.metro.name;
      case RouteCategory.orangeLine:
        return TransitSystem.orangeLine.name;
    }
  }
}

final routeCategoryProvider = StateProvider<RouteCategory>((ref) => RouteCategory.all);

final routesFutureProvider = FutureProvider<List<TransitRoute>>((ref) async {
  final service = ref.watch(routesServiceProvider);
  final category = ref.watch(routeCategoryProvider);
  final routes = await service.fetchRoutes(system: category.systemParam);
  
  // Sort routes: Speedo Bus (feeder) routes by code (SP01, SP02, etc.), others by name
  routes.sort((a, b) {
    // If both are Speedo Bus (feeder) routes, sort by code
    if (category == RouteCategory.feeder || 
        (category == RouteCategory.all && 
         a.system == TransitSystem.feeder.name && 
         b.system == TransitSystem.feeder.name)) {
      // Extract numeric part from code (e.g., SP01 -> 1, SP02 -> 2)
      final aCode = a.code.toUpperCase();
      final bCode = b.code.toUpperCase();
      
      // Check if codes start with SP and have numbers
      if (aCode.startsWith('SP') && bCode.startsWith('SP')) {
        try {
          final aNum = int.tryParse(aCode.substring(2)) ?? 999;
          final bNum = int.tryParse(bCode.substring(2)) ?? 999;
          return aNum.compareTo(bNum);
        } catch (e) {
          // If parsing fails, fall back to code comparison
          return aCode.compareTo(bCode);
        }
      }
    }
    // For other routes or mixed systems, sort by name
    return a.name.compareTo(b.name);
  });
  
  return routes;
});

final routeDetailProvider = FutureProvider.family<TransitRoute, String>((ref, id) async {
  final service = ref.watch(routesServiceProvider);
  return service.fetchRouteDetail(id);
});

// Search query provider
final routeSearchQueryProvider = StateProvider<String>((ref) => '');

// Search results provider - searches routes by code or name (e.g., SP01, OL01, MET01)
final routeSearchResultsProvider = FutureProvider<List<TransitRoute>>((ref) async {
  final searchQuery = ref.watch(routeSearchQueryProvider);
  if (searchQuery.isEmpty || searchQuery.trim().isEmpty) {
    // If no search query, return empty list
    return [];
  }
  
  final service = ref.watch(routesServiceProvider);
  final results = await service.searchRoutesByCode(searchQuery.trim());
  results.sort((a, b) => a.name.compareTo(b.name));
  return results;
});


