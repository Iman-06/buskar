// lib/data/models/planner_request.dart
class PlannerRequest {
  const PlannerRequest({
    required this.origin,
    required this.destination,
    required this.preferredTime,
    this.preferArrival = false,
  });

  factory PlannerRequest.fromJson(Map<String, dynamic> json) {
    return PlannerRequest(
      origin: LocationPoint.fromJson(json['origin'] as Map<String, dynamic>),
      destination: LocationPoint.fromJson(json['destination'] as Map<String, dynamic>),
      preferredTime: DateTime.parse(json['time']?.toString() ?? DateTime.now().toIso8601String()),
      preferArrival: json['prefer_arrival'] as bool? ?? false,
    );
  }

  final LocationPoint origin;
  final LocationPoint destination;
  final DateTime preferredTime;
  final bool preferArrival;

  Map<String, dynamic> toJson() => {
        'origin': origin.toJson(),
        'destination': destination.toJson(),
        'time': preferredTime.toIso8601String(),
        'prefer_arrival': preferArrival,
      };
}

class LocationPoint {
  const LocationPoint({this.stopId, this.latitude, this.longitude});

  factory LocationPoint.fromJson(Map<String, dynamic> json) {
    return LocationPoint(
      stopId: json['stop_id']?.toString(),
      latitude: (json['lat'] as num?)?.toDouble(),
      longitude: (json['lng'] as num?)?.toDouble(),
    );
  }

  final String? stopId;
  final double? latitude;
  final double? longitude;

  Map<String, dynamic> toJson() => {
        'stop_id': stopId,
        'lat': latitude,
        'lng': longitude,
      }..removeWhere((key, value) => value == null);
}

