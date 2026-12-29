// lib/data/services/routes_service.dart
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../models/transit_models.dart';
import 'api_client.dart';

class RoutesService {
  RoutesService({required this.client, required this.config});

  final Dio client;
  final AppConfig config;

  final _mock = _MockRouteBackend();

  Future<List<TransitRoute>> fetchRoutes({String? system}) async {
    if (config.useMockData) {
      return _mock.fetchRoutes(system: system);
    }
    final response = await client.get<List<dynamic>>('/routes', queryParameters: {'system': system});
    return (response.data ?? [])
        .map((item) => TransitRoute.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<TransitRoute> fetchRouteDetail(String id) async {
    if (config.useMockData) {
      return _mock.fetchRouteDetail(id);
    }
    final response = await client.get<Map<String, dynamic>>('/routes/$id');
    return TransitRoute.fromJson(response.data ?? <String, dynamic>{});
  }

  Future<List<TransitStop>> fetchNearbyStops({
    required double latitude,
    required double longitude,
    double radiusKm = 1.5,
  }) async {
    if (config.useMockData) {
      return _mock.fetchNearbyStops(latitude: latitude, longitude: longitude, radiusKm: radiusKm);
    }
    final response = await client.get<List<dynamic>>(
      '/stops/nearby',
      queryParameters: {
        'lat': latitude,
        'lng': longitude,
        'radius_km': radiusKm,
      },
    );
    return (response.data ?? [])
        .map((item) => TransitStop.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<TransitRoute>> searchRoutesByCode(String query) async {
    if (config.useMockData) {
      // Mock implementation - search in mock routes by code or name
      final allRoutes = await _mock.fetchRoutes();
      final lowerQuery = query.toLowerCase();
      return allRoutes.where((route) {
        return route.code.toLowerCase().contains(lowerQuery) ||
               route.name.toLowerCase().contains(lowerQuery);
      }).toList();
    }
    final response = await client.get<List<dynamic>>(
      '/routes/search',
      queryParameters: {'query': query},
    );
    return (response.data ?? [])
        .map((item) => TransitRoute.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }
}

class _MockRouteBackend {
  _MockRouteBackend();

  final List<TransitRoute> _routes = _mockRoutesData.map(TransitRoute.fromJson).toList(growable: false);

  Future<List<TransitRoute>> fetchRoutes({String? system}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (system == null || system == 'all') {
      return _routes;
    }
    return _routes.where((route) => route.system == system).toList(growable: false);
  }

  Future<TransitRoute> fetchRouteDetail(String id) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return _routes.firstWhere((route) => route.id == id || route.code == id);
  }

  Future<List<TransitStop>> fetchNearbyStops({
    required double latitude,
    required double longitude,
    required double radiusKm,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final radiusMeters = radiusKm * 1000;
    final List<TransitStop> results = [];
    for (final route in _routes) {
      for (final stop in route.stops) {
        final distance = _distanceMeters(latitude, longitude, stop.latitude, stop.longitude);
        if (distance <= radiusMeters) {
          results.add(stop);
        }
      }
    }
    results.sort((a, b) {
      final distanceA = _distanceMeters(latitude, longitude, a.latitude, a.longitude);
      final distanceB = _distanceMeters(latitude, longitude, b.latitude, b.longitude);
      return distanceA.compareTo(distanceB);
    });
    return results.take(10).toList(growable: false);
  }

  double _distanceMeters(double lat1, double lon1, double lat2, double lon2) {
    const earthRadius = 6371000.0;
    final dLat = _degreesToRadians(lat2 - lat1);
    final dLon = _degreesToRadians(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) + cos(_degreesToRadians(lat1)) * cos(_degreesToRadians(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  double _degreesToRadians(double degrees) => degrees * pi / 180;
}

// Sample dataset covering feeder route, metro, and orange line references.
final List<Map<String, dynamic>> _mockRoutesData = [
  {
    'id': 'frt03',
    'code': 'FRT03',
    'name': 'Rana Town to Railway Station',
    'description': 'Connects Rana Town neighborhoods to the Lahore Railway Station via key downtown stops.',
    'system': TransitSystem.feeder.name,
    'primary_color': '#E53935',
    'hero_image': 'https://images.unsplash.com/photo-1551522435-a13afa10f103?auto=format&fit=crop&w=1200&q=80',
    'operating_hours': '06:00 AM - 11:00 PM',
    'frequency_minutes': 20,
    'polyline_geojson': '{"type":"LineString","coordinates":[[74.3042,31.5785],[74.3150,31.5834],[74.3298,31.5901],[74.3580,31.5932]]}',
    'stops': [
      {
        'id': 'stp_rana_town',
        'name': 'Rana Town',
        'lat': 31.5785,
        'lng': 74.3042,
        'sequence': 1,
        'frequency_text': 'Every 20 min',
      },
      {
        'id': 'stp_nazim',
        'name': 'Nazim Road',
        'lat': 31.5802,
        'lng': 74.3099,
        'sequence': 2,
        'frequency_text': 'Every 20 min',
      },
      {
        'id': 'stp_haider',
        'name': 'Haider Road',
        'lat': 31.5842,
        'lng': 74.3179,
        'sequence': 3,
        'frequency_text': 'Every 20 min',
      },
      {
        'id': 'stp_college',
        'name': 'College Road',
        'lat': 31.5895,
        'lng': 74.3266,
        'sequence': 4,
        'frequency_text': 'Every 20 min',
      },
      {
        'id': 'stp_rachna',
        'name': 'Rachna Town',
        'lat': 31.5932,
        'lng': 74.3358,
        'sequence': 5,
        'frequency_text': 'Every 20 min',
      },
      {
        'id': 'stp_azadi',
        'name': 'Azadi Chowk',
        'lat': 31.5925,
        'lng': 74.3471,
        'sequence': 6,
        'frequency_text': 'Every 20 min',
      },
      {
        'id': 'stp_railway',
        'name': 'Railway Station',
        'lat': 31.5828,
        'lng': 74.3580,
        'sequence': 7,
        'frequency_text': 'Every 20 min',
      },
    ],
    'timetables': [
      {
        'day_type': 'weekday',
        'first_departure': '06:00',
        'last_departure': '23:00',
        'frequency_minutes': 20,
      },
      {
        'day_type': 'weekend',
        'first_departure': '07:00',
        'last_departure': '23:30',
        'frequency_minutes': 25,
      },
    ],
  },
  {
    'id': 'frt04',
    'code': 'FRT04',
    'name': 'R.A. Bazar to Chungi Amar Sidhu',
    'description': 'Popular feeder route linking the cantonment to southern residential areas.',
    'system': TransitSystem.feeder.name,
    'primary_color': '#C62828',
    'hero_image': 'https://images.unsplash.com/photo-1568605117036-5fe5e7bab0b7?auto=format&fit=crop&w=1200&q=80',
    'operating_hours': '06:00 AM - 11:00 PM',
    'frequency_minutes': 15,
    'polyline_geojson': '{"type":"LineString","coordinates":[[74.4030,31.4910],[74.3800,31.5030],[74.3580,31.5090]]}',
    'stops': [
      {
        'id': 'stp_ra_bazar',
        'name': 'R.A Bazar',
        'lat': 31.4910,
        'lng': 74.4030,
        'sequence': 1,
        'frequency_text': 'Every 15 min',
      },
      {
        'id': 'stp_cantonment',
        'name': 'Cantonment Board',
        'lat': 31.4975,
        'lng': 74.3942,
        'sequence': 2,
        'frequency_text': 'Every 15 min',
      },
      {
        'id': 'stp_tufail',
        'name': 'Tufail Road',
        'lat': 31.5020,
        'lng': 74.3880,
        'sequence': 3,
        'frequency_text': 'Every 15 min',
      },
      {
        'id': 'stp_fortress',
        'name': 'Fortress Stadium',
        'lat': 31.5073,
        'lng': 74.3812,
        'sequence': 4,
        'frequency_text': 'Every 15 min',
      },
      {
        'id': 'stp_chungi',
        'name': 'Chungi Amar Sidhu',
        'lat': 31.5090,
        'lng': 74.3580,
        'sequence': 5,
        'frequency_text': 'Every 15 min',
      },
    ],
    'timetables': [
      {
        'day_type': 'weekday',
        'first_departure': '06:10',
        'last_departure': '22:40',
        'frequency_minutes': 15,
      },
      {
        'day_type': 'weekend',
        'first_departure': '07:10',
        'last_departure': '22:00',
        'frequency_minutes': 20,
      },
    ],
  },
  {
    'id': 'metro01',
    'code': 'MET01',
    'name': 'Shahdara Station to Gajju Mata',
    'description': 'Lahore Metro Bus System trunk line spanning the city north to south.',
    'system': TransitSystem.metro.name,
    'primary_color': '#D84315',
    'hero_image': 'https://images.unsplash.com/photo-1489515217757-5fd1be406fef?auto=format&fit=crop&w=1200&q=80',
    'operating_hours': '06:00 AM - 10:00 PM',
    'frequency_minutes': 3,
    'polyline_geojson': '{"type":"LineString","coordinates":[[74.3000,31.6200],[74.3200,31.6000],[74.3400,31.5600],[74.3600,31.5200]]}',
    'stops': [
      {
        'id': 'metro_shahdara',
        'name': 'Shahdara Station',
        'lat': 31.6200,
        'lng': 74.3000,
        'sequence': 1,
        'frequency_text': 'Every 3 min',
      },
      {
        'id': 'metro_niazi',
        'name': 'Niazi Chowk Station',
        'lat': 31.6100,
        'lng': 74.3100,
        'sequence': 2,
        'frequency_text': 'Every 3 min',
      },
      {
        'id': 'metro_azadi',
        'name': 'Azadi Chowk Station',
        'lat': 31.6000,
        'lng': 74.3200,
        'sequence': 3,
        'frequency_text': 'Every 3 min',
      },
      {
        'id': 'metro_civil_secretariat',
        'name': 'Civil Secretariat',
        'lat': 31.5700,
        'lng': 74.3400,
        'sequence': 4,
        'frequency_text': 'Every 3 min',
      },
      {
        'id': 'metro_model_town',
        'name': 'Model Town',
        'lat': 31.5400,
        'lng': 74.3500,
        'sequence': 5,
        'frequency_text': 'Every 3 min',
      },
      {
        'id': 'metro_gajju_mata',
        'name': 'Gajju Mata',
        'lat': 31.5200,
        'lng': 74.3600,
        'sequence': 6,
        'frequency_text': 'Every 3 min',
      },
    ],
    'timetables': [
      {
        'day_type': 'weekday',
        'first_departure': '06:00',
        'last_departure': '22:00',
        'frequency_minutes': 3,
      },
      {
        'day_type': 'weekend',
        'first_departure': '06:30',
        'last_departure': '22:30',
        'frequency_minutes': 4,
      },
    ],
  },
  {
    'id': 'orange01',
    'code': 'OL01',
    'name': 'Ali Town Station',
    'description': 'Orange Line metro train corridor from Ali Town to Dera Gujran.',
    'system': TransitSystem.orangeLine.name,
    'primary_color': '#FF9800',
    'hero_image': 'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=1200&q=80',
    'operating_hours': '06:00 AM - 10:00 PM',
    'frequency_minutes': 6,
    'polyline_geojson': '{"type":"LineString","coordinates":[[74.2400,31.4500],[74.2800,31.4800],[74.3200,31.5100]]}',
    'stops': [
      {
        'id': 'orange_ali_town',
        'name': 'Ali Town Station',
        'lat': 31.4500,
        'lng': 74.2400,
        'sequence': 1,
        'frequency_text': 'Every 6 min',
      },
      {
        'id': 'orange_thokar',
        'name': 'Thokar Niaz Baig Station',
        'lat': 31.4600,
        'lng': 74.2550,
        'sequence': 2,
        'frequency_text': 'Every 6 min',
      },
      {
        'id': 'orange_canal_view',
        'name': 'Canal View Station',
        'lat': 31.4700,
        'lng': 74.2700,
        'sequence': 3,
        'frequency_text': 'Every 6 min',
      },
      {
        'id': 'orange_wahdat',
        'name': 'Wahdat Road Station',
        'lat': 31.5000,
        'lng': 74.3000,
        'sequence': 4,
        'frequency_text': 'Every 6 min',
      },
      {
        'id': 'orange_dara_gujran',
        'name': 'Dera Gujran',
        'lat': 31.5100,
        'lng': 74.3200,
        'sequence': 5,
        'frequency_text': 'Every 6 min',
      },
    ],
    'timetables': [
      {
        'day_type': 'weekday',
        'first_departure': '06:00',
        'last_departure': '22:00',
        'frequency_minutes': 6,
      },
      {
        'day_type': 'weekend',
        'first_departure': '06:30',
        'last_departure': '22:30',
        'frequency_minutes': 7,
      },
    ],
  },
];

final routesServiceProvider = Provider<RoutesService>((ref) {
  final dio = ref.watch(apiClientProvider);
  final config = ref.watch(appConfigProvider);
  return RoutesService(client: dio, config: config);
});

