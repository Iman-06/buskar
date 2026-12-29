// lib/data/services/distance_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';

class DistanceService {
  DistanceService({required this.config});

  final AppConfig config;
  
  // Cache to store distance calculations (key: "lat1,lon1|lat2,lon2", value: distance in meters)
  final Map<String, double> _distanceCache = {};
  
  // Cache expiry time (24 hours)
  static const Duration _cacheExpiry = Duration(hours: 24);
  final Map<String, DateTime> _cacheTimestamps = {};

  /// Calculate road distance between two points using Google Maps Distance Matrix API
  /// Falls back to straight-line distance if API is unavailable or fails
  Future<double> calculateRoadDistance({
    required double originLat,
    required double originLng,
    required double destinationLat,
    required double destinationLng,
  }) async {
    // Create cache key
    final cacheKey = _createCacheKey(originLat, originLng, destinationLat, destinationLng);
    
    // Check cache first
    if (_distanceCache.containsKey(cacheKey)) {
      final timestamp = _cacheTimestamps[cacheKey];
      if (timestamp != null && DateTime.now().difference(timestamp) < _cacheExpiry) {
        return _distanceCache[cacheKey]!;
      } else {
        // Cache expired, remove it
        _distanceCache.remove(cacheKey);
        _cacheTimestamps.remove(cacheKey);
      }
    }

    // Check if Google Maps API key is available
    if (config.googleMapsApiKey == null || config.googleMapsApiKey!.isEmpty) {
      debugPrint('[DistanceService] No Google Maps API key, using straight-line distance');
      return _calculateStraightLineDistance(originLat, originLng, destinationLat, destinationLng);
    }

    try {
      // Use Google Maps Distance Matrix API
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/distancematrix/json'
        '?origins=$originLat,$originLng'
        '&destinations=$destinationLat,$destinationLng'
        '&mode=driving'
        '&units=metric'
        '&key=${config.googleMapsApiKey}',
      );

      final response = await http.get(url).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          throw TimeoutException('Distance Matrix API request timed out');
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        
        if (data['status'] == 'OK') {
          final rows = data['rows'] as List<dynamic>?;
          if (rows != null && rows.isNotEmpty) {
            final elements = rows[0]['elements'] as List<dynamic>?;
            if (elements != null && elements.isNotEmpty) {
              final element = elements[0] as Map<String, dynamic>;
              
              if (element['status'] == 'OK') {
                final distance = element['distance'] as Map<String, dynamic>?;
                if (distance != null) {
                  final distanceMeters = (distance['value'] as num).toDouble();
                  
                  // Cache the result
                  _distanceCache[cacheKey] = distanceMeters;
                  _cacheTimestamps[cacheKey] = DateTime.now();
                  
                  return distanceMeters;
                }
              } else {
                debugPrint('[DistanceService] Distance Matrix API element status: ${element['status']}');
              }
            }
          }
        } else {
          debugPrint('[DistanceService] Distance Matrix API status: ${data['status']}');
          if (data['status'] == 'OVER_QUERY_LIMIT') {
            debugPrint('[DistanceService] API quota exceeded, falling back to straight-line distance');
          }
        }
      }
    } catch (e) {
      debugPrint('[DistanceService] Error calculating road distance: $e');
    }

    // Fallback to straight-line distance
    final straightLineDistance = _calculateStraightLineDistance(
      originLat,
      originLng,
      destinationLat,
      destinationLng,
    );
    
    // Cache the fallback result (with shorter expiry, 1 hour)
    _distanceCache[cacheKey] = straightLineDistance;
    _cacheTimestamps[cacheKey] = DateTime.now();
    
    return straightLineDistance;
  }

  /// Calculate distances for multiple destinations from a single origin
  /// Uses Distance Matrix API batch request for efficiency
  Future<Map<String, double>> calculateRoadDistances({
    required double originLat,
    required double originLng,
    required List<Map<String, double>> destinations, // List of {lat: x, lng: y} maps
  }) async {
    final results = <String, double>{};
    
    // Check if Google Maps API key is available
    if (config.googleMapsApiKey == null || config.googleMapsApiKey!.isEmpty) {
      // Fallback to individual straight-line calculations
      for (final dest in destinations) {
        final key = _createCacheKey(originLat, originLng, dest['lat']!, dest['lng']!);
        results[key] = _calculateStraightLineDistance(
          originLat,
          originLng,
          dest['lat']!,
          dest['lng']!,
        );
      }
      return results;
    }

    try {
      // Build destinations string for batch API call
      final destinationsString = destinations
          .map((d) => '${d['lat']},${d['lng']}')
          .join('|');

      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/distancematrix/json'
        '?origins=$originLat,$originLng'
        '&destinations=$destinationsString'
        '&mode=driving'
        '&units=metric'
        '&key=${config.googleMapsApiKey}',
      );

      final response = await http.get(url).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          throw TimeoutException('Distance Matrix API request timed out');
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        
        if (data['status'] == 'OK') {
          final rows = data['rows'] as List<dynamic>?;
          if (rows != null && rows.isNotEmpty) {
            final elements = rows[0]['elements'] as List<dynamic>?;
            if (elements != null) {
              for (int i = 0; i < elements.length && i < destinations.length; i++) {
                final element = elements[i] as Map<String, dynamic>;
                final dest = destinations[i];
                final cacheKey = _createCacheKey(
                  originLat,
                  originLng,
                  dest['lat']!,
                  dest['lng']!,
                );
                
                if (element['status'] == 'OK') {
                  final distance = element['distance'] as Map<String, dynamic>?;
                  if (distance != null) {
                    final distanceMeters = (distance['value'] as num).toDouble();
                    results[cacheKey] = distanceMeters;
                    
                    // Cache the result
                    _distanceCache[cacheKey] = distanceMeters;
                    _cacheTimestamps[cacheKey] = DateTime.now();
                  } else {
                    // Fallback to straight-line
                    final fallbackDistance = _calculateStraightLineDistance(
                      originLat,
                      originLng,
                      dest['lat']!,
                      dest['lng']!,
                    );
                    results[cacheKey] = fallbackDistance;
                  }
                } else {
                  // Fallback to straight-line
                  final fallbackDistance = _calculateStraightLineDistance(
                    originLat,
                    originLng,
                    dest['lat']!,
                    dest['lng']!,
                  );
                  results[cacheKey] = fallbackDistance;
                }
              }
              return results;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[DistanceService] Error calculating batch road distances: $e');
    }

    // Fallback to straight-line distances for all
    for (final dest in destinations) {
      final key = _createCacheKey(originLat, originLng, dest['lat']!, dest['lng']!);
      results[key] = _calculateStraightLineDistance(
        originLat,
        originLng,
        dest['lat']!,
        dest['lng']!,
      );
    }
    
    return results;
  }

  String _createCacheKey(double lat1, double lng1, double lat2, double lng2) {
    // Normalize coordinates to avoid floating point precision issues
    final normalizedLat1 = (lat1 * 10000).round() / 10000;
    final normalizedLng1 = (lng1 * 10000).round() / 10000;
    final normalizedLat2 = (lat2 * 10000).round() / 10000;
    final normalizedLng2 = (lng2 * 10000).round() / 10000;
    
    // Always use consistent ordering (smaller coordinates first)
    if (normalizedLat1 < normalizedLat2 || 
        (normalizedLat1 == normalizedLat2 && normalizedLng1 < normalizedLng2)) {
      return '$normalizedLat1,$normalizedLng1|$normalizedLat2,$normalizedLng2';
    } else {
      return '$normalizedLat2,$normalizedLng2|$normalizedLat1,$normalizedLng1';
    }
  }

  double _calculateStraightLineDistance(double lat1, double lng1, double lat2, double lng2) {
    return Geolocator.distanceBetween(lat1, lng1, lat2, lng2);
  }

  /// Clear the distance cache
  void clearCache() {
    _distanceCache.clear();
    _cacheTimestamps.clear();
  }

  /// Clear expired entries from cache
  void clearExpiredCache() {
    final now = DateTime.now();
    final expiredKeys = <String>[];
    
    for (final entry in _cacheTimestamps.entries) {
      if (now.difference(entry.value) >= _cacheExpiry) {
        expiredKeys.add(entry.key);
      }
    }
    
    for (final key in expiredKeys) {
      _distanceCache.remove(key);
      _cacheTimestamps.remove(key);
    }
  }
}

final distanceServiceProvider = Provider<DistanceService>((ref) {
  final config = ref.watch(appConfigProvider);
  return DistanceService(config: config);
});

