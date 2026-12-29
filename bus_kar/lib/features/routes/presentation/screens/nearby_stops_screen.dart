// lib/features/routes/presentation/screens/nearby_stops_screen.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:bus_kar/core/widgets/snackbar_helpers.dart';
import 'package:bus_kar/core/widgets/ui_constants.dart';
import 'package:bus_kar/data/models/transit_models.dart';
import 'package:bus_kar/data/services/routes_service.dart';
import 'package:bus_kar/data/services/distance_service.dart';

class NearbyStopsScreen extends ConsumerStatefulWidget {
  const NearbyStopsScreen({super.key});

  static const routeName = 'nearby_stops';
  static const routePath = '/nearby-stops';

  @override
  ConsumerState<NearbyStopsScreen> createState() => _NearbyStopsScreenState();
}

class _NearbyStopsScreenState extends ConsumerState<NearbyStopsScreen> {
  Position? _currentPosition;
  bool _isLoading = false;
  List<TransitStop> _nearbyStops = [];
  String? _errorMessage;
  Map<String, double> _stopDistances = {}; // Cache for stop distances
  bool _isLoadingDistances = false;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  Future<void> _getCurrentLocation() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Check location permission
      final permission = await Permission.location.request();
      if (!permission.isGranted) {
        setState(() {
          _errorMessage = 'Location permission is required to find nearby stops.';
          _isLoading = false;
        });
        return;
      }

      // Check if location services are enabled
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _errorMessage = 'Please enable location services to find nearby stops.';
          _isLoading = false;
        });
        return;
      }

      // Get current position
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _currentPosition = position;
      });

      // Fetch nearby stops
      await _fetchNearbyStops(position.latitude, position.longitude);
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to get location: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchNearbyStops(double latitude, double longitude) async {
    try {
      final service = ref.read(routesServiceProvider);
      final stops = await service.fetchNearbyStops(
        latitude: latitude,
        longitude: longitude,
        radiusKm: 3.0, // 3km radius to find more stops
      );

      setState(() {
        _nearbyStops = stops;
        _isLoading = false;
      });

      // Calculate road distances for all stops
      _calculateRoadDistances(latitude, longitude);
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to fetch nearby stops: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _calculateRoadDistances(double originLat, double originLng) async {
    if (_nearbyStops.isEmpty || _currentPosition == null) return;

    setState(() {
      _isLoadingDistances = true;
    });

    try {
      final distanceService = ref.read(distanceServiceProvider);
      
      // Prepare destinations list
      final destinations = _nearbyStops.map((stop) => {
        'lat': stop.latitude,
        'lng': stop.longitude,
      }).toList();

      // Calculate distances in batch
      final distances = await distanceService.calculateRoadDistances(
        originLat: originLat,
        originLng: originLng,
        destinations: destinations,
      );

      // Map distances back to stops using cache keys
      final stopDistances = <String, double>{};
      for (final stop in _nearbyStops) {
        final cacheKey = _createCacheKey(originLat, originLng, stop.latitude, stop.longitude);
        if (distances.containsKey(cacheKey)) {
          stopDistances[stop.id] = distances[cacheKey]!;
        }
      }

      if (mounted) {
        setState(() {
          _stopDistances = stopDistances;
          _isLoadingDistances = false;
        });
      }
    } catch (e) {
      debugPrint('[NearbyStopsScreen] Error calculating road distances: $e');
      if (mounted) {
        setState(() {
          _isLoadingDistances = false;
        });
      }
    }
  }

  String _createCacheKey(double lat1, double lng1, double lat2, double lng2) {
    // Normalize coordinates to match distance service cache key format
    final normalizedLat1 = (lat1 * 10000).round() / 10000;
    final normalizedLng1 = (lng1 * 10000).round() / 10000;
    final normalizedLat2 = (lat2 * 10000).round() / 10000;
    final normalizedLng2 = (lng2 * 10000).round() / 10000;
    
    if (normalizedLat1 < normalizedLat2 || 
        (normalizedLat1 == normalizedLat2 && normalizedLng1 < normalizedLng2)) {
      return '$normalizedLat1,$normalizedLng1|$normalizedLat2,$normalizedLng2';
    } else {
      return '$normalizedLat2,$normalizedLng2|$normalizedLat1,$normalizedLng1';
    }
  }

  String _formatDistance(double distanceMeters) {
    if (distanceMeters < 1000) {
      return '${distanceMeters.round()} m';
    } else {
      return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
    }
  }

  Color _getSystemColor(String? system) {
    switch (system) {
      case 'feeder':
        return Colors.red;
      case 'metro':
        return Colors.deepOrange;
      case 'orangeLine':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby Stations'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _getCurrentLocation,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Finding nearby stops...'),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _getCurrentLocation,
                icon: const Icon(Icons.refresh),
                label: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    }

    if (_nearbyStops.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.location_off, size: 64, color: Colors.grey),
              const SizedBox(height: 16),
              Text(
                'No stops found nearby',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                'Try increasing the search radius or check your location.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _getCurrentLocation,
                icon: const Icon(Icons.refresh),
                label: const Text('Search Again'),
              ),
            ],
          ),
        ),
      );
    }

    // Group stops by system
    final stopsBySystem = <String, List<TransitStop>>{};
    for (final stop in _nearbyStops) {
      // Get system from stop's zone or route (we'll need to fetch route info)
      // For now, group all together
      final system = 'all';
      stopsBySystem.putIfAbsent(system, () => []).add(stop);
    }

    return RefreshIndicator(
      onRefresh: _getCurrentLocation,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: kHorizontalPadding, vertical: 16),
        children: [
          if (_currentPosition != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.my_location, color: Colors.blue),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your Location',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '${_currentPosition!.latitude.toStringAsFixed(6)}, ${_currentPosition!.longitude.toStringAsFixed(6)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'Nearby Stops (${_nearbyStops.length})',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 16),
          ..._nearbyStops.map((stop) {
            // Get cached road distance, or calculate straight-line as fallback while loading
            double distance;
            if (_stopDistances.containsKey(stop.id)) {
              distance = _stopDistances[stop.id]!;
            } else if (_currentPosition != null && !_isLoadingDistances) {
              // If not cached and not loading, calculate straight-line as temporary fallback
              distance = Geolocator.distanceBetween(
                _currentPosition!.latitude,
                _currentPosition!.longitude,
                stop.latitude,
                stop.longitude,
              );
            } else {
              distance = 0.0;
            }

            final routes = stop.routeCodes;
            final hasRoutes = routes.isNotEmpty;

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.blue.withOpacity(0.1),
                  child: const Icon(Icons.location_on, color: Colors.blue),
                ),
                title: Text(
                  stop.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasRoutes)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 4),
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: routes.take(5).map((routeCode) {
                            // Determine system from route code
                            String? system;
                            if (routeCode.startsWith('SP')) {
                              system = 'feeder';
                            } else if (routeCode.startsWith('MET')) {
                              system = 'metro';
                            } else if (routeCode.startsWith('OL')) {
                              system = 'orangeLine';
                            }

                            return Chip(
                              label: Text(
                                routeCode,
                                style: const TextStyle(fontSize: 11),
                              ),
                              backgroundColor: _getSystemColor(system).withOpacity(0.1),
                              labelStyle: TextStyle(
                                color: _getSystemColor(system),
                                fontWeight: FontWeight.w600,
                              ),
                              padding: EdgeInsets.zero,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            );
                          }).toList(),
                        ),
                      ),
                    if (routes.length > 5)
                      Text(
                        'and ${routes.length - 5} more route${routes.length - 5 == 1 ? '' : 's'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (stop.frequencyText != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          stop.frequencyText!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _formatDistance(distance),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                    ),
                    const Icon(Icons.arrow_forward_ios, size: 16),
                  ],
                ),
                onTap: () {
                  if (hasRoutes) {
                    showInfoSnackBar(
                      context,
                      message: '${stop.name} - ${routes.length} route${routes.length == 1 ? '' : 's'} available',
                    );
                  } else {
                    showInfoSnackBar(
                      context,
                      message: '${stop.name} - ${_formatDistance(distance)} away',
                    );
                  }
                },
              ),
            );
          }),
        ],
      ),
    );
  }
}

