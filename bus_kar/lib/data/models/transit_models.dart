// lib/data/models/transit_models.dart
import 'dart:convert';

enum TransitSystem { feeder, metro, orangeLine }

class TransitRoute {
  const TransitRoute({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.system,
    required this.primaryColor,
    required this.heroImage,
    required this.operatingHours,
    required this.frequencyMinutes,
    required this.polylineGeoJson,
    this.stops = const [],
    this.timetables = const [],
  });

  factory TransitRoute.fromJson(Map<String, dynamic> json) {
    return TransitRoute(
      id: json['id'].toString(),
      code: json['code']?.toString() ?? json['id'].toString(),
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      system: json['system']?.toString() ?? TransitSystem.feeder.name,
      primaryColor: json['primary_color']?.toString() ?? '#CC2B2B',
      heroImage: json['hero_image']?.toString() ?? '',
      operatingHours: json['operating_hours']?.toString() ?? '06:00 - 22:00',
      frequencyMinutes: (json['frequency_minutes'] as num?)?.toInt() ?? 10,
      polylineGeoJson: json['polyline_geojson']?.toString() ?? '',
      stops: (json['stops'] as List<dynamic>? ?? [])
          .map((item) => TransitStop.fromJson(item as Map<String, dynamic>))
          .toList(),
      timetables: (json['timetables'] as List<dynamic>? ?? [])
          .map((item) => TimetableEntry.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  final String id;
  final String code;
  final String name;
  final String description;
  final String system;
  final String primaryColor;
  final String heroImage;
  final String operatingHours;
  final int frequencyMinutes;
  final String polylineGeoJson;
  final List<TransitStop> stops;
  final List<TimetableEntry> timetables;

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'description': description,
        'system': system,
        'primary_color': primaryColor,
        'hero_image': heroImage,
        'operating_hours': operatingHours,
        'frequency_minutes': frequencyMinutes,
        'polyline_geojson': polylineGeoJson,
        'stops': stops.map((stop) => stop.toJson()).toList(),
        'timetables': timetables.map((entry) => entry.toJson()).toList(),
      };

  TransitRoute copyWith({
    List<TransitStop>? stops,
    List<TimetableEntry>? timetables,
  }) {
    return TransitRoute(
      id: id,
      code: code,
      name: name,
      description: description,
      system: system,
      primaryColor: primaryColor,
      heroImage: heroImage,
      operatingHours: operatingHours,
      frequencyMinutes: frequencyMinutes,
      polylineGeoJson: polylineGeoJson,
      stops: stops ?? this.stops,
      timetables: timetables ?? this.timetables,
    );
  }

  List<List<double>> get decodedPolyline {
    if (polylineGeoJson.isEmpty) return const [];
    try {
      final decoded = jsonDecode(polylineGeoJson) as Map<String, dynamic>;
      final coords = decoded['coordinates'] as List<dynamic>? ?? [];
      return coords
          .map((item) => (item as List<dynamic>)
              .map((value) => (value as num).toDouble())
              .toList(growable: false))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }
}

class TransitStop {
  const TransitStop({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.sequence,
    this.zone,
    this.frequencyText,
    this.routeCodes = const [],
  });

  factory TransitStop.fromJson(Map<String, dynamic> json) {
    return TransitStop(
      id: json['id'].toString(),
      name: json['name']?.toString() ?? '',
      latitude: (json['lat'] as num?)?.toDouble() ?? 0,
      longitude: (json['lng'] as num?)?.toDouble() ?? 0,
      sequence: (json['sequence'] as num?)?.toInt() ?? 0,
      zone: json['zone']?.toString(),
      frequencyText: json['frequency_text']?.toString(),
      routeCodes: (json['route_codes'] as List<dynamic>?)
              ?.map((code) => code.toString())
              .toList(growable: false) ??
          const [],
    );
  }

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final int sequence;
  final String? zone;
  final String? frequencyText;
  final List<String> routeCodes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'lat': latitude,
        'lng': longitude,
        'sequence': sequence,
        'zone': zone,
        'frequency_text': frequencyText,
        'route_codes': routeCodes,
      };
}

class TimetableEntry {
  const TimetableEntry({
    required this.dayType,
    required this.firstDeparture,
    required this.lastDeparture,
    required this.frequencyMinutes,
  });

  factory TimetableEntry.fromJson(Map<String, dynamic> json) {
    return TimetableEntry(
      dayType: json['day_type']?.toString() ?? 'weekday',
      firstDeparture: json['first_departure']?.toString() ?? '06:00',
      lastDeparture: json['last_departure']?.toString() ?? '22:00',
      frequencyMinutes: (json['frequency_minutes'] as num?)?.toInt() ?? 10,
    );
  }

  final String dayType;
  final String firstDeparture;
  final String lastDeparture;
  final int frequencyMinutes;

  Map<String, dynamic> toJson() => {
        'day_type': dayType,
        'first_departure': firstDeparture,
        'last_departure': lastDeparture,
        'frequency_minutes': frequencyMinutes,
      };
}

class JourneyItinerary {
  const JourneyItinerary({
    required this.id,
    required this.totalDurationMinutes,
    required this.walkingMinutes,
    required this.transitMinutes,
    required this.transfers,
    required this.segments,
  });

  factory JourneyItinerary.fromJson(Map<String, dynamic> json) {
    return JourneyItinerary(
      id: json['id']?.toString() ?? '',
      totalDurationMinutes: (json['total_duration_minutes'] as num?)?.toInt() ?? 0,
      walkingMinutes: (json['walking_minutes'] as num?)?.toInt() ?? 0,
      transitMinutes: (json['transit_minutes'] as num?)?.toInt() ?? 0,
      transfers: (json['transfers'] as num?)?.toInt() ?? 0,
      segments: (json['segments'] as List<dynamic>? ?? [])
          .map((item) => JourneySegment.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  final String id;
  final int totalDurationMinutes;
  final int walkingMinutes;
  final int transitMinutes;
  final int transfers;
  final List<JourneySegment> segments;

  Map<String, dynamic> toJson() => {
        'id': id,
        'total_duration_minutes': totalDurationMinutes,
        'walking_minutes': walkingMinutes,
        'transit_minutes': transitMinutes,
        'transfers': transfers,
        'segments': segments.map((segment) => segment.toJson()).toList(),
      };
}

enum JourneySegmentType { walk, ride, transfer }

class JourneySegment {
  const JourneySegment({
    required this.type,
    required this.title,
    required this.description,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    this.distanceMeters,
    this.routeCode,
    this.boardStop,
    this.alightStop,
  });

  factory JourneySegment.fromJson(Map<String, dynamic> json) {
    return JourneySegment(
      type: JourneySegmentType.values.firstWhere(
        (element) => element.name == json['type'],
        orElse: () => JourneySegmentType.walk,
      ),
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      startTime: json['start_time']?.toString() ?? '',
      endTime: json['end_time']?.toString() ?? '',
      durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 0,
      distanceMeters: (json['distance_meters'] as num?)?.toInt(),
      routeCode: json['route_code']?.toString(),
      boardStop: json['board_stop']?.toString(),
      alightStop: json['alight_stop']?.toString(),
    );
  }

  final JourneySegmentType type;
  final String title;
  final String description;
  final String startTime;
  final String endTime;
  final int durationMinutes;
  final int? distanceMeters;
  final String? routeCode;
  final String? boardStop;
  final String? alightStop;

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'title': title,
        'description': description,
        'start_time': startTime,
        'end_time': endTime,
        'duration_minutes': durationMinutes,
        'distance_meters': distanceMeters,
        'route_code': routeCode,
        'board_stop': boardStop,
        'alight_stop': alightStop,
      };
}

