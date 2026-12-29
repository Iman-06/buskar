// lib/data/services/planner_service.dart
import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bus_kar/core/config/app_config.dart';
import 'package:bus_kar/data/models/planner_request.dart';
import 'package:bus_kar/data/models/transit_models.dart';
import 'package:bus_kar/data/services/api_client.dart';
import 'package:bus_kar/data/services/routes_service.dart';

class PlannerService {
  PlannerService({required this.client, required this.config, required this.routesService});

  final Dio client;
  final AppConfig config;
  final RoutesService routesService;

  final _mock = _MockPlannerBackend();

  Future<List<JourneyItinerary>> planJourney(PlannerRequest request) async {
    try {
      if (config.useMockData) {
        final routes = await routesService.fetchRoutes().timeout(
          const Duration(seconds: 10),
          onTimeout: () => throw TimeoutException('Routes fetch timed out'),
        );
        return _mock.planJourney(request, routes: routes);
      }
      final response = await client.post<Map<String, dynamic>>(
        '/planner',
        data: request.toJson(),
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw TimeoutException('Planner request timed out'),
      );
      final itineraries = response.data?['itineraries'] as List<dynamic>? ?? [];
      return itineraries.map((item) => JourneyItinerary.fromJson(item as Map<String, dynamic>)).toList(growable: false);
    } catch (e) {
      // Re-throw with context
      throw Exception('Failed to plan journey: $e');
    }
  }
}

class _MockPlannerBackend {
  Future<List<JourneyItinerary>> planJourney(PlannerRequest request, {required List<TransitRoute> routes}) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (routes.isEmpty) return const [];

    final random = Random(request.hashCode);
    final itineraryCount = min(3, routes.length);

    return List.generate(itineraryCount, (index) {
      final route = routes[index % routes.length];
      final totalDuration = 35 + random.nextInt(25);
      final walking = 5 + random.nextInt(8);
      final transit = totalDuration - walking - random.nextInt(5);
      final transferCount = index == 0 ? 0 : 1;

      return JourneyItinerary(
        id: 'mock_${route.id}_$index',
        totalDurationMinutes: totalDuration,
        walkingMinutes: walking,
        transitMinutes: transit,
        transfers: transferCount,
        segments: [
          JourneySegment(
            type: JourneySegmentType.walk,
            title: 'Walk to ${route.stops.first.name}',
            description: 'Head towards the nearest stop.',
            startTime: _formatTime(request.preferredTime),
            endTime: _formatTime(request.preferredTime.add(Duration(minutes: walking))),
            durationMinutes: walking,
            distanceMeters: 450 + random.nextInt(200),
          ),
          JourneySegment(
            type: JourneySegmentType.ride,
            title: 'Board ${route.code}',
            description: 'Stay on until ${route.stops[route.stops.length ~/ 2].name}',
            startTime: _formatTime(request.preferredTime.add(Duration(minutes: walking))),
            endTime: _formatTime(request.preferredTime.add(Duration(minutes: walking + transit))),
            durationMinutes: transit,
            routeCode: route.code,
            boardStop: route.stops.first.name,
            alightStop: route.stops[route.stops.length ~/ 2].name,
          ),
          if (transferCount > 0)
            JourneySegment(
              type: JourneySegmentType.transfer,
              title: 'Transfer to ${routes[(index + 1) % routes.length].code}',
              description: 'Walk across the platform.',
              startTime: _formatTime(request.preferredTime.add(Duration(minutes: walking + transit))),
              endTime: _formatTime(request.preferredTime.add(Duration(minutes: totalDuration))),
              durationMinutes: totalDuration - walking - transit,
              routeCode: routes[(index + 1) % routes.length].code,
            ),
        ],
      );
    });
  }

  String _formatTime(DateTime time) {
    final hours = time.hour.toString().padLeft(2, '0');
    final minutes = time.minute.toString().padLeft(2, '0');
    return '$hours:$minutes';
  }
}

final plannerServiceProvider = Provider<PlannerService>((ref) {
  final dio = ref.watch(apiClientProvider);
  final config = ref.watch(appConfigProvider);
  final routesService = ref.watch(routesServiceProvider);
  return PlannerService(client: dio, config: config, routesService: routesService);
});


