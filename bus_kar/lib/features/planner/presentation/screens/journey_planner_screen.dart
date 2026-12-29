// lib/features/planner/presentation/screens/journey_planner_screen.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bus_kar/core/widgets/async_value_widget.dart';
import 'package:bus_kar/core/widgets/snackbar_helpers.dart';
import 'package:bus_kar/data/models/planner_request.dart';
import 'package:bus_kar/data/models/transit_models.dart';
import 'package:bus_kar/data/services/routes_service.dart';
import 'package:bus_kar/features/planner/application/planner_providers.dart';
import 'package:bus_kar/features/planner/presentation/widgets/itinerary_card.dart';
import 'package:bus_kar/features/routes/application/routes_providers.dart';
import 'package:bus_kar/features/routes/presentation/screens/route_detail_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:bus_kar/core/config/app_config.dart';
import 'package:bus_kar/data/services/google_directions_service.dart';

class JourneyPlannerScreen extends ConsumerStatefulWidget {
  const JourneyPlannerScreen({super.key});

  static const routeName = 'planner';
  static const routePath = '/planner';

  @override
  ConsumerState<JourneyPlannerScreen> createState() => _JourneyPlannerScreenState();
}

class _JourneyPlannerScreenState extends ConsumerState<JourneyPlannerScreen> {
  final _originController = TextEditingController();
  final _destinationController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  DateTime _selectedTime = DateTime.now();
  bool _preferArrival = false;
  bool _isSearching = false;

  // NEW: Store selected stop for origin/destination
  TransitStop? _selectedOriginStop;
  TransitStop? _selectedDestStop;

  @override
  void dispose() {
    _originController.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  // NEW: Show stop picker dialog
  Future<TransitStop?> _showStopPicker(BuildContext context, String title) async {
    try {
      // IMPORTANT: Always fetch ALL routes regardless of category filter
      // This ensures all stops from all systems are available
      final routesService = ref.read(routesServiceProvider);
      
      // Fetch all routes (no system filter)
      List<TransitRoute> routes;
      try {
        routes = await routesService.fetchRoutes(system: null);
      } catch (e) {
        debugPrint('[StopPicker] Error fetching routes: $e');
        // Fallback: try with routesFutureProvider but ensure category is 'all'
        final currentCategory = ref.read(routeCategoryProvider);
        if (currentCategory != RouteCategory.all) {
          // Temporarily set to 'all' to get all routes
          ref.read(routeCategoryProvider.notifier).state = RouteCategory.all;
          await Future.delayed(const Duration(milliseconds: 100));
        }
        final routesAsync = ref.read(routesFutureProvider);
        routes = await routesAsync.when(
          data: (data) => data,
          loading: () async {
            await Future.delayed(const Duration(milliseconds: 200));
            final retry = ref.read(routesFutureProvider);
            return retry.when(
              data: (data) => data,
              loading: () => const <TransitRoute>[],
              error: (_, __) => const <TransitRoute>[],
            );
          },
          error: (_, __) => const <TransitRoute>[],
        );
      }

      if (routes.isEmpty) {
        if (mounted) {
          showErrorSnackBar(context, message: 'No routes available. Please try again later.');
        }
        return null;
      }

      // Get all unique stops from ALL routes (using id as key to avoid duplicates)
      // But also preserve stops that might have same ID but different names/sequences
      final allStopsMap = <String, TransitStop>{};
      final allStopsList = <TransitStop>[];
      
      for (final route in routes) {
        for (final stop in route.stops) {
          // Use stop ID as primary key, but if same ID exists, prefer the one with more info
          if (!allStopsMap.containsKey(stop.id)) {
            allStopsMap[stop.id] = stop;
            allStopsList.add(stop);
          } else {
            // If stop already exists, merge route codes if different
            final existingStop = allStopsMap[stop.id]!;
            final existingCodes = existingStop.routeCodes.toSet();
            final newCodes = stop.routeCodes.toSet();
            final combinedCodes = {...existingCodes, ...newCodes}.toList();
            
            // Create updated stop with combined route codes
            if (combinedCodes.length > existingCodes.length) {
              final updatedStop = TransitStop(
                id: stop.id,
                name: stop.name,
                latitude: stop.latitude,
                longitude: stop.longitude,
                sequence: stop.sequence,
                zone: stop.zone ?? existingStop.zone,
                frequencyText: stop.frequencyText ?? existingStop.frequencyText,
                routeCodes: combinedCodes,
              );
              allStopsMap[stop.id] = updatedStop;
              // Update in list too
              final index = allStopsList.indexWhere((s) => s.id == stop.id);
              if (index != -1) {
                allStopsList[index] = updatedStop;
              }
            }
          }
        }
      }
      
      // Sort stops alphabetically by name
      final stopsList = allStopsList..sort((a, b) => a.name.compareTo(b.name));
      
      debugPrint('[StopPicker] Loaded ${routes.length} routes with ${stopsList.length} unique stops');

      if (stopsList.isEmpty) {
        if (mounted) {
          showErrorSnackBar(context, message: 'No stops available.');
        }
        return null;
      }

      if (!mounted) return null;

      return showDialog<TransitStop>(
        context: context,
        builder: (context) => _StopPickerDialog(
          title: title,
          stops: stopsList,
        ),
      );
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, message: 'Failed to load stops: $e');
      }
      return null;
    }
  }

  void _searchJourney() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Try to find stops by name if not already selected
    if (_selectedOriginStop == null || _selectedDestStop == null) {
      // Try to find stops from routes
      try {
        final routesAsync = ref.read(routesFutureProvider);
        final routes = await routesAsync.when(
          data: (data) => Future.value(data),
          loading: () async {
            await Future.delayed(const Duration(milliseconds: 100));
            final retry = ref.read(routesFutureProvider);
            return retry.when(
              data: (data) => data,
              loading: () => const <TransitRoute>[],
              error: (_, __) => const <TransitRoute>[],
            );
          },
          error: (_, __) => Future.value(const <TransitRoute>[]),
        );

        // Search for stops by name - find ALL matching stops, then pick the best match
        List<TransitStop> matchingOriginStops = [];
        List<TransitStop> matchingDestStops = [];
        
        final originText = _originController.text.toLowerCase().trim();
        final destText = _destinationController.text.toLowerCase().trim();

        for (final route in routes) {
          for (final stop in route.stops) {
            final stopName = stop.name.toLowerCase();
            
            // Check for origin matches
            if (stopName.contains(originText) || originText.contains(stopName)) {
              if (!matchingOriginStops.any((s) => s.id == stop.id)) {
                matchingOriginStops.add(stop);
              }
            }
            
            // Check for destination matches
            if (stopName.contains(destText) || destText.contains(stopName)) {
              if (!matchingDestStops.any((s) => s.id == stop.id)) {
                matchingDestStops.add(stop);
              }
            }
          }
        }

        // Find the best matching stops - prefer exact matches, then partial
        TransitStop? foundOrigin;
        TransitStop? foundDest;
        
        // For origin: prefer exact match, or first match
        if (matchingOriginStops.isNotEmpty) {
          foundOrigin = matchingOriginStops.firstWhere(
            (s) => s.name.toLowerCase() == originText,
            orElse: () => matchingOriginStops.first,
          );
        }
        
        // For destination: prefer exact match, or first match
        if (matchingDestStops.isNotEmpty) {
          foundDest = matchingDestStops.firstWhere(
            (s) => s.name.toLowerCase() == destText,
            orElse: () => matchingDestStops.first,
          );
        }

        if (foundOrigin == null || foundDest == null) {
          if (foundOrigin == null) {
            debugPrint('[JourneyPlanner] Could not find origin stop matching: $_originController.text');
            debugPrint('[JourneyPlanner] Available origin matches: ${matchingOriginStops.map((s) => s.name).join(", ")}');
          }
          if (foundDest == null) {
            debugPrint('[JourneyPlanner] Could not find destination stop matching: $_destinationController.text');
            debugPrint('[JourneyPlanner] Available destination matches: ${matchingDestStops.map((s) => s.name).join(", ")}');
          }
          showErrorSnackBar(context, message: 'Please select stops from the list using the picker');
          return;
        }
        
        debugPrint('[JourneyPlanner] Selected origin: ${foundOrigin.name} (ID: ${foundOrigin.id})');
        debugPrint('[JourneyPlanner] Selected destination: ${foundDest.name} (ID: ${foundDest.id})');

        setState(() {
          _selectedOriginStop = foundOrigin;
          _selectedDestStop = foundDest;
        });
      } catch (e) {
        showErrorSnackBar(context, message: 'Please select both origin and destination stops');
        return;
      }
    }

    setState(() => _isSearching = true);

    try {
      // Create planner request with actual stop IDs
    final req = PlannerRequest(
        origin: LocationPoint(stopId: _selectedOriginStop!.id),
        destination: LocationPoint(stopId: _selectedDestStop!.id),
      preferredTime: _selectedTime,
      preferArrival: _preferArrival,
    );

    // Update provider to trigger search
    ref.read(plannerRequestProvider.notifier).state = req;

      // Wait a bit for the search to complete
      await Future.delayed(const Duration(milliseconds: 800));
      
      // Get the first itinerary result
      final itinerariesAsync = ref.read(itinerariesProvider);
      final itineraries = await itinerariesAsync.when(
        data: (data) => data,
        loading: () => const <JourneyItinerary>[],
        error: (_, __) => const <JourneyItinerary>[],
      );
      
      if (mounted) {
        if (itineraries.isNotEmpty) {
          // Open map with the first itinerary
          _showJourneyMap(context, itineraries.first);
        } else {
          showErrorSnackBar(context, message: 'No routes found between these stops');
        }
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, message: 'Search failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSearching = false);
      }
    }
  }

  void _swapOriginDestination() {
    setState(() {
      final tempStop = _selectedOriginStop;
      final tempText = _originController.text;
      
      _selectedOriginStop = _selectedDestStop;
      _selectedDestStop = tempStop;
      
      _originController.text = _destinationController.text;
      _destinationController.text = tempText;
    });
  }

  Future<void> _showJourneyMap(BuildContext context, JourneyItinerary itinerary) async {
    try {
      // Get all routes to find route polylines
      final routesAsync = ref.read(routesFutureProvider);
      final routes = await routesAsync.when(
        data: (data) => data,
        loading: () => const <TransitRoute>[],
        error: (_, __) => const <TransitRoute>[],
      );

      // Build path points from itinerary segments
      final pathPoints = <LatLng>[];
      final markers = <Marker>{};
      final polylines = <Polyline>{};

      // Add origin marker
      if (_selectedOriginStop != null) {
        markers.add(
          Marker(
            markerId: const MarkerId('origin'),
            position: LatLng(_selectedOriginStop!.latitude, _selectedOriginStop!.longitude),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            infoWindow: InfoWindow(title: 'Origin', snippet: _selectedOriginStop!.name),
          ),
        );
        pathPoints.add(LatLng(_selectedOriginStop!.latitude, _selectedOriginStop!.longitude));
      }

      // Get Google Directions service if API key is available
      final config = ref.read(appConfigProvider);
      GoogleDirectionsService? directionsService;
      if (config.googleMapsApiKey != null && config.googleMapsApiKey!.isNotEmpty) {
        directionsService = GoogleDirectionsService(apiKey: config.googleMapsApiKey);
      }

      // Process segments to build path
      for (final segment in itinerary.segments) {
        if (segment.type == JourneySegmentType.ride && segment.routeCode != null) {
          // Find the route
          final route = routes.firstWhere(
            (r) => r.code == segment.routeCode,
            orElse: () => routes.isNotEmpty ? routes.first : const TransitRoute(
              id: '',
              code: '',
              name: '',
              description: '',
              system: '',
              primaryColor: '#CC2B2B',
              heroImage: '',
              operatingHours: '',
              frequencyMinutes: 10,
              polylineGeoJson: '',
            ),
          );

          // Find board and alight stops in the route
          TransitStop? boardStop;
          TransitStop? alightStop;
          
          if (segment.boardStop != null) {
            boardStop = _findStopByName(routes, segment.boardStop!);
          }
          if (segment.alightStop != null) {
            alightStop = _findStopByName(routes, segment.alightStop!);
          }

          // Filter polyline to show only the segment between board and alight stops
          List<LatLng> segmentPoints = [];
          
          // Sort stops by sequence (needed for all cases)
          final sortedStops = List<TransitStop>.from(route.stops)..sort((a, b) => a.sequence.compareTo(b.sequence));
          
          // If we have both stops, try to get road-following route from Google Directions API
          if (boardStop != null && alightStop != null) {
            final boardSeq = sortedStops.indexWhere((s) => s.id == boardStop!.id);
            final alightSeq = sortedStops.indexWhere((s) => s.id == alightStop!.id);
            
            if (boardSeq != -1 && alightSeq != -1) {
              // Get intermediate stops between board and alight
              final startSeq = boardSeq < alightSeq ? boardSeq : alightSeq;
              final endSeq = boardSeq > alightSeq ? boardSeq : alightSeq;
              final intermediateStops = sortedStops.sublist(startSeq + 1, endSeq);
              
              // Try to get road-following route from Google Directions API
              if (directionsService != null) {
                try {
                  final roadRoute = await directionsService.getRoadRoute(
                    origin: LatLng(boardStop.latitude, boardStop.longitude),
                    destination: LatLng(alightStop.latitude, alightStop.longitude),
                    waypoints: intermediateStops.isEmpty ? null : intermediateStops
                        .map((stop) => LatLng(stop.latitude, stop.longitude))
                        .toList(),
                    travelMode: 'driving',
                  );
                  
                  if (roadRoute.isNotEmpty) {
                    // Use road-following route from Google
                    segmentPoints = roadRoute;
                    // Ensure exact stop positions at start and end
                    segmentPoints[0] = LatLng(boardStop.latitude, boardStop.longitude);
                    segmentPoints[segmentPoints.length - 1] = LatLng(alightStop.latitude, alightStop.longitude);
                  } else {
                    // Fallback to database polyline or stops
                    segmentPoints = _getRoutePoints(route, boardStop, alightStop, sortedStops, boardSeq, alightSeq);
                  }
                } catch (e) {
                  debugPrint('Google Directions API error: $e');
                  // Fallback to database polyline or stops
                  segmentPoints = _getRoutePoints(route, boardStop, alightStop, sortedStops, boardSeq, alightSeq);
                }
              } else {
                // No API key - use database polyline or stops
                segmentPoints = _getRoutePoints(route, boardStop, alightStop, sortedStops, boardSeq, alightSeq);
              }
            } else {
              // Stops not found in route - use fallback
              segmentPoints = _getRoutePoints(route, boardStop, alightStop, sortedStops, -1, -1);
            }
          } else {
            // Missing stops - use fallback
            segmentPoints = _getRoutePoints(route, boardStop, alightStop, sortedStops, -1, -1);
          }

          if (segmentPoints.isNotEmpty) {
            pathPoints.addAll(segmentPoints);
            
            // Add shadow/border line first (so it renders behind)
            polylines.add(
              Polyline(
                polylineId: PolylineId('route_${segment.routeCode}_shadow'),
                points: segmentPoints,
                color: Colors.white,
                width: 14, // White shadow/border for visibility
                geodesic: true,
                jointType: JointType.round,
                endCap: Cap.roundCap,
                startCap: Cap.roundCap,
              ),
            );
            
            // Add prominent route polyline (like Google Maps) with bright orange color
            polylines.add(
              Polyline(
                polylineId: PolylineId('route_${segment.routeCode}'),
                points: segmentPoints,
                color: const Color(0xFFFF6600), // Bright orange like Google Maps
                width: 10, // Thicker line for better visibility
                geodesic: true,
                jointType: JointType.round,
                endCap: Cap.roundCap,
                startCap: Cap.roundCap,
              ),
            );
          }

          // Add markers for board and alight stops
          if (boardStop != null) {
            markers.add(
              Marker(
                markerId: MarkerId('board_${segment.routeCode}'),
                position: LatLng(boardStop.latitude, boardStop.longitude),
                icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
                infoWindow: InfoWindow(
                  title: 'Board ${segment.routeCode}',
                  snippet: boardStop.name,
                ),
              ),
            );
          }

          if (alightStop != null) {
            markers.add(
              Marker(
                markerId: MarkerId('alight_${segment.routeCode}'),
                position: LatLng(alightStop.latitude, alightStop.longitude),
                icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
                infoWindow: InfoWindow(
                  title: 'Alight ${segment.routeCode}',
                  snippet: alightStop.name,
                ),
              ),
            );
          }

          // Add markers for all intermediate stops in this segment
          if (boardStop != null && alightStop != null && route.stops.isNotEmpty) {
            TransitStop? boardStopInRoute;
            TransitStop? alightStopInRoute;
            
            try {
              boardStopInRoute = route.stops.firstWhere(
                (s) => s.id == boardStop!.id,
              );
            } catch (_) {
              // Stop not found in route, skip intermediate stops
            }
            
            try {
              alightStopInRoute = route.stops.firstWhere(
                (s) => s.id == alightStop!.id,
              );
            } catch (_) {
              // Stop not found in route, skip intermediate stops
            }

            if (boardStopInRoute != null && alightStopInRoute != null) {
              final boardSeq = boardStopInRoute.sequence;
              final alightSeq = alightStopInRoute.sequence;

              for (final stop in route.stops) {
                if (stop.id == boardStop.id || stop.id == alightStop.id) continue;
                
                final stopSeq = stop.sequence;
                final isInSegment = (boardSeq < alightSeq && stopSeq > boardSeq && stopSeq < alightSeq) ||
                                    (boardSeq > alightSeq && stopSeq < boardSeq && stopSeq > alightSeq);
                
                if (isInSegment) {
                  markers.add(
                    Marker(
                      markerId: MarkerId('intermediate_${segment.routeCode}_${stop.id}'),
                      position: LatLng(stop.latitude, stop.longitude),
                      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
                      infoWindow: InfoWindow(
                        title: stop.name,
                        snippet: 'Intermediate stop on ${segment.routeCode}',
                      ),
                    ),
                  );
                }
              }
            }
          }
        } else if (segment.type == JourneySegmentType.walk && segment.distanceMeters != null) {
          // For walking segments, draw a dashed line connecting stops
          // Get the last point from pathPoints and the next stop
          if (pathPoints.isNotEmpty && _selectedDestStop != null) {
            final walkStartPoint = pathPoints.last;
            final walkEndPoint = LatLng(_selectedDestStop!.latitude, _selectedDestStop!.longitude);
            
            // Add a subtle walking path line
            polylines.add(
              Polyline(
                polylineId: const PolylineId('walk_path'),
                points: [walkStartPoint, walkEndPoint],
                color: Colors.grey.withOpacity(0.6),
                width: 4,
                patterns: [PatternItem.dash(15), PatternItem.gap(10)],
                geodesic: true,
              ),
            );
          }
        }
      }

      // Add destination marker
      if (_selectedDestStop != null) {
        markers.add(
          Marker(
            markerId: const MarkerId('destination'),
            position: LatLng(_selectedDestStop!.latitude, _selectedDestStop!.longitude),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            infoWindow: InfoWindow(title: 'Destination', snippet: _selectedDestStop!.name),
          ),
        );
        if (pathPoints.isEmpty || 
            pathPoints.last.latitude != _selectedDestStop!.latitude ||
            pathPoints.last.longitude != _selectedDestStop!.longitude) {
          pathPoints.add(LatLng(_selectedDestStop!.latitude, _selectedDestStop!.longitude));
        }
      }

      // Calculate center point for camera
      double centerLat = 31.5204;
      double centerLng = 74.3587;
      if (pathPoints.isNotEmpty) {
        final lats = pathPoints.map((p) => p.latitude).toList();
        final lngs = pathPoints.map((p) => p.longitude).toList();
        centerLat = (lats.reduce((a, b) => a + b) / lats.length);
        centerLng = (lngs.reduce((a, b) => a + b) / lngs.length);
      }

      // Remove the dashed blue line - we're using the highlighted route polylines instead
      // This ensures the route is shown as one continuous highlighted path

      if (mounted) {
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          useSafeArea: true,
          builder: (context) => _JourneyMapSheet(
            origin: _selectedOriginStop,
            destination: _selectedDestStop,
            markers: markers,
            polylines: polylines,
            centerLat: centerLat,
            centerLng: centerLng,
            itinerary: itinerary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, message: 'Failed to show map: $e');
      }
    }
  }

  TransitStop? _findStopByName(List<TransitRoute> routes, String stopName) {
    for (final route in routes) {
      for (final stop in route.stops) {
        if (stop.name.toLowerCase().contains(stopName.toLowerCase()) ||
            stopName.toLowerCase().contains(stop.name.toLowerCase())) {
          return stop;
        }
      }
    }
    return null;
  }


  double _distanceBetween(double lat1, double lon1, double lat2, double lon2) {
    return Geolocator.distanceBetween(lat1, lon1, lat2, lon2);
  }

  /// Get route points using database polyline or stops as fallback
  List<LatLng> _getRoutePoints(
    TransitRoute route,
    TransitStop? boardStop,
    TransitStop? alightStop,
    List<TransitStop> sortedStops,
    int boardSeq,
    int alightSeq,
  ) {
    // Get route polyline points from database
    final allRoutePoints = route.decodedPolyline
        .map((point) => LatLng(point[1], point[0])) // GeoJSON uses [lng, lat]
        .toList();

    List<LatLng> segmentPoints = [];

    if (boardStop != null && alightStop != null && boardSeq != -1 && alightSeq != -1) {
      final startSeq = boardSeq < alightSeq ? boardSeq : alightSeq;
      final endSeq = boardSeq > alightSeq ? boardSeq : alightSeq;
      
      final intermediateStops = sortedStops.sublist(startSeq, endSeq + 1);
      final stopBasedPoints = intermediateStops
          .map((stop) => LatLng(stop.latitude, stop.longitude))
          .toList();
      
      // Prefer database polyline if available and has enough points
      if (allRoutePoints.length >= 3) {
        int? boardIndex;
        int? alightIndex;
        double minBoardDist = double.infinity;
        double minAlightDist = double.infinity;

        for (int i = 0; i < allRoutePoints.length; i++) {
          final point = allRoutePoints[i];
          final boardDist = _distanceBetween(
            boardStop.latitude,
            boardStop.longitude,
            point.latitude,
            point.longitude,
          );
          final alightDist = _distanceBetween(
            alightStop.latitude,
            alightStop.longitude,
            point.latitude,
            point.longitude,
          );

          if (boardDist < minBoardDist) {
            minBoardDist = boardDist;
            boardIndex = i;
          }
          if (alightDist < minAlightDist) {
            minAlightDist = alightDist;
            alightIndex = i;
          }
        }

        if (boardIndex != null && alightIndex != null && 
            minBoardDist < 200 && minAlightDist < 200) {
          if (boardIndex < alightIndex) {
            segmentPoints = allRoutePoints.sublist(boardIndex, alightIndex + 1);
          } else {
            segmentPoints = allRoutePoints.sublist(alightIndex, boardIndex + 1).reversed.toList();
          }
          segmentPoints[0] = LatLng(boardStop.latitude, boardStop.longitude);
          segmentPoints[segmentPoints.length - 1] = LatLng(alightStop.latitude, alightStop.longitude);
        } else {
          segmentPoints = stopBasedPoints;
        }
      } else {
        segmentPoints = stopBasedPoints;
      }
    } else if (allRoutePoints.length >= 3) {
      segmentPoints = allRoutePoints;
      if (boardStop != null) {
        segmentPoints.insert(0, LatLng(boardStop.latitude, boardStop.longitude));
      }
      if (alightStop != null) {
        segmentPoints.add(LatLng(alightStop.latitude, alightStop.longitude));
      }
    } else if (sortedStops.isNotEmpty) {
      segmentPoints = sortedStops
          .map((stop) => LatLng(stop.latitude, stop.longitude))
          .toList();
    } else if (boardStop != null && alightStop != null) {
      segmentPoints = [
        LatLng(boardStop.latitude, boardStop.longitude),
        LatLng(alightStop.latitude, alightStop.longitude),
      ];
    }

    return segmentPoints;
  }

  @override
  Widget build(BuildContext context) {
    // Wrap in error boundary to prevent crashes
    try {
      return Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),
                // Origin and Destination Fields with Icons
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      // Origin Field
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Red Circle Icon
                          Padding(
                            padding: const EdgeInsets.only(top: 16, right: 12),
                            child: Column(
                              children: [
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.red,
                                    border: Border.all(color: Colors.white, width: 2),
                                  ),
                                ),
                                Container(
                                  width: 2,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: Colors.red.withOpacity(0.3),
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: _isSearching ? null : () async {
                                final stop = await _showStopPicker(context, 'Select Origin Stop');
                                if (stop != null && mounted) {
                                  setState(() {
                                    _selectedOriginStop = stop;
                                    _originController.text = stop.name;
                                  });
                                }
                              },
                              child: IgnorePointer(
                                child: TextFormField(
                                  controller: _originController,
                                  decoration: InputDecoration(
                                    hintText: 'Enter origin',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                  validator: (value) {
                                    if (_selectedOriginStop == null && (value == null || value.isEmpty)) {
                                      return 'Please enter origin';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Swap Button
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            onPressed: _isSearching ? null : _swapOriginDestination,
                            icon: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.red, width: 2),
                                color: Colors.white,
                              ),
                              child: const Icon(
                                Icons.swap_vert,
                                color: Colors.red,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Destination Field
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Red Pin Icon
                          Padding(
                            padding: const EdgeInsets.only(top: 16, right: 12),
                            child: Icon(
                              Icons.place,
                              color: Colors.red,
                              size: 24,
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: _isSearching ? null : () async {
                                final stop = await _showStopPicker(context, 'Select Destination Stop');
                                if (stop != null && mounted) {
                                  setState(() {
                                    _selectedDestStop = stop;
                                    _destinationController.text = stop.name;
                                  });
                                }
                              },
                              child: IgnorePointer(
                                child: TextFormField(
                                  controller: _destinationController,
                                  decoration: InputDecoration(
                                    hintText: 'Enter destination',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                  validator: (value) {
                                    if (_selectedDestStop == null && (value == null || value.isEmpty)) {
                                      return 'Please enter destination';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                // Search Journey Button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isSearching ? null : _searchJourney,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey[300],
                      foregroundColor: Colors.grey[800],
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      elevation: 0,
                    ),
                    child: _isSearching
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Search Journey',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 40),
        // Itineraries
        Builder(
          builder: (context) {
            return Consumer(
              builder: (context, ref, child) {
                try {
                  final request = ref.watch(plannerRequestProvider);
                  if (request == null) {
                    return const _EmptyItineraryState();
                  }
                  
                  final itinerariesAsync = ref.watch(itinerariesProvider);
                  return AsyncValueWidget(
                    value: itinerariesAsync,
                    builder: (itineraries) {
                      if (itineraries.isEmpty) {
                        return const _NoRoutesFoundState();
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Journey Options (${itineraries.length})',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 12),
                          ...itineraries.map(
                            (itinerary) => Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: ItineraryCard(
                                itinerary: itinerary,
                                onSelect: () async {
                                  try {
                                    // Find the route from the first ride segment
                                    final rideSegment = itinerary.segments.firstWhere(
                                      (s) => s.type == JourneySegmentType.ride && s.routeCode != null,
                                      orElse: () => itinerary.segments.first,
                                    );
                                    
                                    if (rideSegment.routeCode != null) {
                                      // Get all routes to find the route ID
                                      final routesAsync = ref.read(routesFutureProvider);
                                      final routes = await routesAsync.when(
                                        data: (data) => data,
                                        loading: () => const <TransitRoute>[],
                                        error: (_, __) => const <TransitRoute>[],
                                      );
                                      
                                      final route = routes.firstWhere(
                                        (r) => r.code == rideSegment.routeCode,
                                        orElse: () => routes.isNotEmpty ? routes.first : throw Exception('Route not found'),
                                      );
                                      
                                      // Navigate to route detail screen
                                      if (mounted) {
                                        context.goNamed(
                                          RouteDetailScreen.routeName,
                                          pathParameters: {'id': route.id},
                                          extra: route,
                                        );
                                      }
                                    } else {
                                      // Fallback: show map if no route code
                                      await _showJourneyMap(context, itinerary);
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      debugPrint('[JourneyPlanner] Error navigating to route: $e');
                                      showErrorSnackBar(context, message: 'Failed to open route: $e');
                                    }
                                  }
                                },
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                    loadingIndicator: const SizedBox(
                      height: 100,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    empty: const _EmptyItineraryState(),
                  );
                } catch (e, stackTrace) {
                  debugPrint('[JourneyPlanner] Error in Consumer builder: $e');
                  debugPrint('[JourneyPlanner] Stack trace: $stackTrace');
                  return _ErrorState(message: 'Error loading itineraries: ${e.toString()}');
                }
              },
            );
          },
        ),
              ],
            ),
          ),
        ),
      );
    } catch (e, stackTrace) {
      debugPrint('[JourneyPlanner] Fatal error in build: $e');
      debugPrint('[JourneyPlanner] Stack trace: $stackTrace');
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 64, color: Colors.red),
                  const SizedBox(height: 16),
                  Text(
                    'Error loading planner',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Please try again or restart the app.',
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Error: ${e.toString()}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () {
                      // Try to rebuild
                      setState(() {});
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
  }

}

// NEW: Stop picker dialog widget
class _StopPickerDialog extends StatefulWidget {
  const _StopPickerDialog({
    required this.title,
    required this.stops,
  });

  final String title;
  final List<TransitStop> stops;

  @override
  State<_StopPickerDialog> createState() => _StopPickerDialogState();
}

class _StopPickerDialogState extends State<_StopPickerDialog> {
  final _searchController = TextEditingController();
  List<TransitStop> _filteredStops = [];

  @override
  void initState() {
    super.initState();
    _filteredStops = widget.stops;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filterStops(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredStops = widget.stops;
      } else {
        _filteredStops = widget.stops
            .where((stop) => stop.name.toLowerCase().contains(query.toLowerCase()))
            .toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Container(
        constraints: const BoxConstraints(maxHeight: 600, maxWidth: 400),
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Search stops...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: _filterStops,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // Stops list
            Expanded(
              child: _filteredStops.isEmpty
                  ? Center(
                      child: Text(
                        'No stops found',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    )
                  : ListView.builder(
                      itemCount: _filteredStops.length,
                      itemBuilder: (context, index) {
                        final stop = _filteredStops[index];
                        return ListTile(
                          leading: const Icon(Icons.place),
                          title: Text(stop.name),
                          subtitle: Text('ID: ${stop.id}'),
                          onTap: () => Navigator.of(context).pop(stop),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyItineraryState extends StatelessWidget {
  const _EmptyItineraryState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ready to search',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            'Select origin and destination stops, then click "Search Journey" to find routes.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _NoRoutesFoundState extends StatelessWidget {
  const _NoRoutesFoundState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Theme.of(context).colorScheme.errorContainer,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline,
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Text(
                'No routes found',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'No direct or transfer routes available between selected stops. Try selecting different stops.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Theme.of(context).colorScheme.errorContainer,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Error',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
        ],
      ),
    );
  }
}

// Journey Map Sheet Widget
class _JourneyMapSheet extends StatefulWidget {
  const _JourneyMapSheet({
    required this.origin,
    required this.destination,
    required this.markers,
    required this.polylines,
    required this.centerLat,
    required this.centerLng,
    required this.itinerary,
  });

  final TransitStop? origin;
  final TransitStop? destination;
  final Set<Marker> markers;
  final Set<Polyline> polylines;
  final double centerLat;
  final double centerLng;
  final JourneyItinerary itinerary;

  @override
  State<_JourneyMapSheet> createState() => _JourneyMapSheetState();
}

class _JourneyMapSheetState extends State<_JourneyMapSheet> {
  GoogleMapController? _mapController;
  bool _locationPermissionGranted = false;

  @override
  void initState() {
    super.initState();
    _requestLocationPermission();
  }

  Future<void> _requestLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    PermissionStatus status = await Permission.location.request();
    
    if (status.isGranted) {
      setState(() {
        _locationPermissionGranted = true;
      });
    }
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initialCamera = CameraPosition(
      target: LatLng(widget.centerLat, widget.centerLng),
      zoom: 12.0,
    );

    return Scaffold(
      body: SizedBox(
        height: MediaQuery.of(context).size.height,
        child: Column(
          children: [
            // Header with journey info
            Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${widget.origin?.name ?? "Origin"} → ${widget.destination?.name ?? "Destination"}',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${widget.itinerary.totalDurationMinutes} min • ${widget.itinerary.transfers} transfer${widget.itinerary.transfers == 1 ? '' : 's'}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Map
          Expanded(
            child: GoogleMap(
              initialCameraPosition: initialCamera,
              markers: widget.markers,
              polylines: widget.polylines,
              myLocationButtonEnabled: true,
              myLocationEnabled: _locationPermissionGranted,
              compassEnabled: true,
              zoomControlsEnabled: true,
              mapType: MapType.normal,
              onMapCreated: (controller) async {
                setState(() {
                  _mapController = controller;
                });
                
                // Wait a bit for the map to render, then fit bounds to show entire route
                await Future.delayed(const Duration(milliseconds: 300));
                if (mounted && (widget.markers.isNotEmpty || widget.polylines.isNotEmpty)) {
                  _fitBounds();
                }
              },
            ),
          ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openInGoogleMaps(),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Open in Google Maps'),
      ),
    );
  }

  Future<void> _openInGoogleMaps() async {
    if (widget.origin == null || widget.destination == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Origin and destination are required')),
      );
      return;
    }

    // Build waypoints from all polyline points (excluding shadow polylines)
    final waypoints = <String>[];
    for (final polyline in widget.polylines) {
      if (!polyline.polylineId.value.contains('_shadow') && 
          !polyline.polylineId.value.contains('walk')) {
        // Add waypoints from route polylines (take every 5th point to avoid URL length issues)
        for (int i = 0; i < polyline.points.length; i += 5) {
          final point = polyline.points[i];
          waypoints.add('${point.latitude},${point.longitude}');
        }
      }
    }

    // Build Google Maps URL
    final waypointsParam = waypoints.isNotEmpty ? '&waypoints=${waypoints.join('|')}' : '';
    final url = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&origin=${widget.origin!.latitude},${widget.origin!.longitude}'
      '&destination=${widget.destination!.latitude},${widget.destination!.longitude}'
      '$waypointsParam'
      '&travelmode=transit',
    );

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open Google Maps')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening Google Maps: $e')),
        );
      }
    }
  }

  void _fitBounds() {
    if (_mapController == null) return;

    // Collect all points from markers and polylines
    final allPoints = <LatLng>[];
    
    // Add marker positions
    for (final marker in widget.markers) {
      allPoints.add(marker.position);
    }
    
    // Add polyline points (prioritize route polylines, skip shadow polylines for bounds)
    for (final polyline in widget.polylines) {
      if (!polyline.polylineId.value.contains('_shadow')) {
        allPoints.addAll(polyline.points);
      }
    }

    if (allPoints.isEmpty) return;

    // Calculate bounds with proper padding
    double minLat = allPoints.map((p) => p.latitude).reduce((a, b) => a < b ? a : b);
    double maxLat = allPoints.map((p) => p.latitude).reduce((a, b) => a > b ? a : b);
    double minLng = allPoints.map((p) => p.longitude).reduce((a, b) => a < b ? a : b);
    double maxLng = allPoints.map((p) => p.longitude).reduce((a, b) => a > b ? a : b);
    
    // Add padding to show the entire route clearly
    final latPadding = (maxLat - minLat) * 0.15; // 15% padding
    final lngPadding = (maxLng - minLng) * 0.15;

    final bounds = LatLngBounds(
      southwest: LatLng(
        minLat - latPadding,
        minLng - lngPadding,
      ),
      northeast: LatLng(
        maxLat + latPadding,
        maxLng + lngPadding,
      ),
    );

    // Use better padding (100 pixels) to ensure route is fully visible
    _mapController!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 120));
  }
}