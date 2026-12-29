// lib/features/routes/presentation/screens/route_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:url_launcher/url_launcher.dart';

import 'package:bus_kar/core/providers/app_startup_provider.dart';
import 'package:bus_kar/core/widgets/async_value_widget.dart';
import 'package:bus_kar/core/widgets/ui_constants.dart';
import 'package:bus_kar/core/widgets/snackbar_helpers.dart';
import 'package:bus_kar/core/widgets/adaptive_image.dart';
import 'package:bus_kar/data/models/transit_models.dart';
import 'package:bus_kar/features/routes/application/routes_providers.dart';
import 'package:bus_kar/features/routes/presentation/widgets/stop_timeline.dart';

class RouteDetailScreen extends ConsumerWidget {
  const RouteDetailScreen({super.key, required this.routeId, this.initialRoute});

  final String routeId;
  final TransitRoute? initialRoute;

  static const routeName = 'route_detail';
  static const subPath = ':id';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routeAsync = ref.watch(routeDetailProvider(routeId));
    final heroRoute = initialRoute;
    final user = ref.watch(appStartupProvider).user;
    final isFavorite = (user?.favorites ?? []).contains(routeId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Route detail'),
        actions: [
          IconButton(
            icon: Icon(isFavorite ? Icons.star : Icons.star_border),
            onPressed: () async {
              try {
                await ref.read(appStartupProvider.notifier).toggleFavorite(routeId);
                if (context.mounted) {
                  showInfoSnackBar(
                    context,
                    message: isFavorite ? 'Removed from favorites' : 'Added to favorites',
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  showErrorSnackBar(
                    context,
                    message: 'Failed to update favorites. Please try again.',
                  );
                }
              }
            },
          ),
        ],
      ),
      body: AsyncValueWidget(
        value: heroRoute != null ? AsyncValue.data(heroRoute) : routeAsync,
        builder: (route) => _RouteDetailBody(route: route),
      ),
    );
  }
}

class _RouteDetailBody extends StatefulWidget {
  const _RouteDetailBody({required this.route});

  final TransitRoute route;

  @override
  State<_RouteDetailBody> createState() => _RouteDetailBodyState();
}

class _RouteDetailBodyState extends State<_RouteDetailBody> {
  GoogleMapController? mapController;

  @override
  void dispose() {
    mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final theme = Theme.of(context);
    final polylinePoints = route.decodedPolyline
        .map((point) => LatLng(point[1], point[0])) // GeoJSON uses [lng, lat]
        .toList(growable: false);
    // Sort stops by sequence to ensure proper hierarchy display
    final stops = List<TransitStop>.from(route.stops)
      ..sort((a, b) => a.sequence.compareTo(b.sequence));

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(kCardRadius)),
          child: Stack(
            children: [
              AspectRatio(
                aspectRatio: 3 / 1, // Changed from 16/9 to make smaller
                child: AdaptiveImage(
                  imagePath: route.heroImage,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Container(
                      color: Colors.black12,
                      child: const Center(child: CircularProgressIndicator()),
                    );
                  },
                ),
              ),
              Positioned(
                left: 16,
                bottom: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    route.operatingHours,
                    style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kHorizontalPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(route.name, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(route.description, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: (kIsWeb || 
                           defaultTargetPlatform == TargetPlatform.windows ||
                           defaultTargetPlatform == TargetPlatform.linux ||
                           defaultTargetPlatform == TargetPlatform.macOS)
                    ? () {
                        showInfoSnackBar(
                          context,
                          message: 'Map view is not available on desktop/web. Please use the mobile app.',
                        );
                      }
                    : () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => RouteMapScreen(
                              stops: stops,
                              polylinePoints: polylinePoints,
                              routeColor: route.primaryColor,
                              routeName: route.name,
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.map_outlined),
                label: const Text('View on map'),
              ),
              const SizedBox(height: 24),
              Text('Stops & frequency', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        StopTimeline(stops: stops),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kHorizontalPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Timetable', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              ...route.timetables.map(
                (entry) => ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: Text(entry.dayType.toUpperCase()),
                  subtitle: Text('First ${entry.firstDeparture} · Last ${entry.lastDeparture}'),
                  trailing: Text('Every ${entry.frequencyMinutes} min'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class RouteMapScreen extends StatefulWidget {
  const RouteMapScreen({
    super.key,
    required this.stops,
    required this.polylinePoints,
    required this.routeColor,
    required this.routeName,
  });

  final List<TransitStop> stops;
  final List<LatLng> polylinePoints;
  final String routeColor;
  final String routeName;

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  GoogleMapController? _mapController;
  bool _locationPermissionGranted = false;
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    _requestLocationPermission();
  }

  Future<void> _requestLocationPermission() async {
    // Check if location services are enabled
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enable location services to see your current location on the map.'),
          ),
        );
      }
      return;
    }

    // Request location permission
    PermissionStatus status = await Permission.location.request();
    
    if (status.isGranted) {
      setState(() {
        _locationPermissionGranted = true;
      });
      
      // Get current location
      try {
        Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        setState(() {
          _currentPosition = position;
        });
        
        // Center map on user's location
        if (_mapController != null && _currentPosition != null) {
          _mapController!.animateCamera(
            CameraUpdate.newLatLngZoom(
              LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
              14.0,
            ),
          );
        }
      } catch (e) {
        // Location could not be determined, but permission is granted
        // The location button will still work
      }
    } else if (status.isPermanentlyDenied) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Location permission is permanently denied. Please enable it in app settings.'),
            action: SnackBarAction(
              label: 'Open Settings',
              onPressed: () => openAppSettings(),
            ),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  Color _parseColor(String colorString, BuildContext context) {
    try {
      return Color(int.parse(colorString.replaceFirst('#', '0xFF')));
    } catch (_) {
      return Theme.of(context).colorScheme.primary;
    }
  }

  void _fitBounds() {
    if (_mapController == null) return;

    // Collect all points from markers and polylines
    final allPoints = <LatLng>[];
    
    // Add stop positions
    for (final stop in widget.stops) {
      allPoints.add(LatLng(stop.latitude, stop.longitude));
    }
    
    // Add polyline points
    final effectivePolylinePoints = widget.polylinePoints.isNotEmpty && widget.polylinePoints.length >= 2
        ? widget.polylinePoints
        : widget.stops.map((stop) => LatLng(stop.latitude, stop.longitude)).toList();
    allPoints.addAll(effectivePolylinePoints);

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

    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(bounds, 120.0),
    );
  }

  Future<void> _openInGoogleMaps() async {
    if (widget.stops.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No stops available to show in Google Maps')),
      );
      return;
    }

    // Build waypoints from stops
    final waypoints = widget.stops
        .map((stop) => '${stop.latitude},${stop.longitude}')
        .join('|');

    // Use first stop as origin and last stop as destination
    final origin = widget.stops.first;
    final destination = widget.stops.last;

    // Build Google Maps URL with waypoints
    final url = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&origin=${origin.latitude},${origin.longitude}'
      '&destination=${destination.latitude},${destination.longitude}'
      '&waypoints=$waypoints'
      '&travelmode=transit',
    );

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open Google Maps')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening Google Maps: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final initialCamera = CameraPosition(
      target: widget.stops.isNotEmpty 
          ? LatLng(widget.stops.first.latitude, widget.stops.first.longitude) 
          : const LatLng(31.5204, 74.3587),
      zoom: 12.5,
    );
    
    final markers = widget.stops
        .map(
          (stop) => Marker(
            markerId: MarkerId(stop.id),
            position: LatLng(stop.latitude, stop.longitude),
            infoWindow: InfoWindow(title: stop.name),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          ),
        )
        .toSet();

    // Fallback polyline if actual polylinePoints are empty
    final List<LatLng> effectivePolylinePoints = widget.polylinePoints.isNotEmpty && widget.polylinePoints.length >= 2
        ? widget.polylinePoints
        : widget.stops.map((stop) => LatLng(stop.latitude, stop.longitude)).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.routeName),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openInGoogleMaps(),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Open in Google Maps'),
      ),
      body: GoogleMap(
        initialCameraPosition: initialCamera,
        polylines: {
          if (effectivePolylinePoints.isNotEmpty && effectivePolylinePoints.length >= 2) ...[
            // Add shadow/border line first (so it renders behind)
            Polyline(
              polylineId: const PolylineId('route_polyline_shadow'),
              points: effectivePolylinePoints,
              color: Colors.white,
              width: 14, // White shadow/border for visibility
              geodesic: true,
              jointType: JointType.round,
              endCap: Cap.roundCap,
              startCap: Cap.roundCap,
            ),
            // Add prominent route polyline (like Google Maps) with route color
            Polyline(
              polylineId: const PolylineId('route_polyline'),
              points: effectivePolylinePoints,
              color: _parseColor(widget.routeColor, context),
              width: 10, // Thicker line for better visibility
              geodesic: true,
              jointType: JointType.round,
              endCap: Cap.roundCap,
              startCap: Cap.roundCap,
            ),
          ],
        },
        markers: markers,
        myLocationButtonEnabled: true,
        myLocationEnabled: _locationPermissionGranted,
        compassEnabled: true,
        zoomControlsEnabled: true,
        mapType: MapType.normal,
        onMapCreated: (controller) async {
          setState(() {
            _mapController = controller;
          });
          
          // Fit bounds to show entire route after a short delay
          await Future.delayed(const Duration(milliseconds: 300));
          if (mounted) {
            _fitBounds();
          }
        },
      ),
    );
  }
}

