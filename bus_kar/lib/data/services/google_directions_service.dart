// lib/data/services/google_directions_service.dart
import 'dart:convert';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

class GoogleDirectionsService {
  GoogleDirectionsService({required this.apiKey});

  final String? apiKey;

  /// Get road-following route between multiple waypoints using Google Directions API
  /// Returns a list of LatLng points that follow actual roads
  Future<List<LatLng>> getRoadRoute({
    required LatLng origin,
    required LatLng destination,
    List<LatLng>? waypoints,
    String travelMode = 'driving',
  }) async {
    if (apiKey == null || apiKey!.isEmpty) {
      throw Exception('Google Maps API key is not configured');
    }

    try {
      // Build waypoints parameter if provided
      String waypointsParam = '';
      if (waypoints != null && waypoints.isNotEmpty) {
        final waypointStrings = waypoints.map((wp) => '${wp.latitude},${wp.longitude}').join('|');
        waypointsParam = '&waypoints=$waypointStrings';
      }

      // Build the Directions API URL
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json?'
        'origin=${origin.latitude},${origin.longitude}'
        '&destination=${destination.latitude},${destination.longitude}'
        '$waypointsParam'
        '&mode=$travelMode'
        '&key=$apiKey',
      );

      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data['status'] == 'OK' && data['routes'] != null && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final legs = route['legs'] as List;

          // Combine all points from all legs
          final List<LatLng> points = [];

          for (final leg in legs) {
            final steps = leg['steps'] as List;
            for (final step in steps) {
              final polyline = step['polyline'];
              if (polyline != null && polyline['points'] != null) {
                final decodedPoints = _decodePolyline(polyline['points']);
                points.addAll(decodedPoints);
              }
            }
          }

          return points;
        } else {
          throw Exception('Directions API error: ${data['status']} - ${data['error_message'] ?? 'Unknown error'}');
        }
      } else {
        throw Exception('HTTP error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to get road route: $e');
    }
  }

  /// Decode Google's encoded polyline string to list of LatLng
  List<LatLng> _decodePolyline(String encoded) {
    final List<LatLng> points = [];
    int index = 0;
    int len = encoded.length;
    int lat = 0;
    int lng = 0;

    while (index < len) {
      int shift = 0;
      int result = 0;
      int b;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      int dlat = ((result & 1) != 0) ? ~(result >> 1) : (result >> 1);
      lat += dlat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      int dlng = ((result & 1) != 0) ? ~(result >> 1) : (result >> 1);
      lng += dlng;

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }

    return points;
  }
}

