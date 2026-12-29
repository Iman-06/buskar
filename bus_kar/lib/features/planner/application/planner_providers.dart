// lib/features/planner/application/planner_providers.dart
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bus_kar/data/models/planner_request.dart';
import 'package:bus_kar/data/models/transit_models.dart';
import 'package:bus_kar/data/services/planner_service.dart';

final plannerRequestProvider = StateProvider<PlannerRequest?>((ref) => null);

final itinerariesProvider = FutureProvider.autoDispose<List<JourneyItinerary>>((ref) async {
  final request = ref.watch(plannerRequestProvider);
  // Don't fetch if no request has been made yet
  if (request == null) {
    return const <JourneyItinerary>[];
  }
  try {
    final service = ref.watch(plannerServiceProvider);
    final result = await service.planJourney(request);
    return result;
  } catch (e, stackTrace) {
    // Log error but still return empty list to prevent crashes
    // The AsyncValueWidget will show the error state
    debugPrint('[PlannerProvider] Error planning journey: $e');
    debugPrint('[PlannerProvider] Stack trace: $stackTrace');
    rethrow; // Re-throw so AsyncValueWidget can show error
  }
});


