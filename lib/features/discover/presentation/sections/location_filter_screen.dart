import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/theme/zenya_theme.dart';

enum _LocationProblem {
  none,
  servicesDisabled,
  permissionDenied,
  permissionDeniedForever,
  unknown,
}

class LocationFilterScreen extends StatefulWidget {
  const LocationFilterScreen({super.key});

  @override
  State<LocationFilterScreen> createState() => _LocationFilterScreenState();
}

class _LocationFilterScreenState extends State<LocationFilterScreen>
    with WidgetsBindingObserver {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  GoogleMapController? _mapController;

  bool _loading = true;
  bool _saving = false;
  bool _mapSharingEnabled = false;
  bool _requestingPermission = false;

  double _radiusKm = 50;

  LatLng? _myLocation;

  Set<Marker> _markers = {};
  Set<Circle> _circles = {};
  List<Map<String, dynamic>> _visibleMatches = [];

  _LocationProblem _problem = _LocationProblem.none;

  String get _uid => _auth.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupLocation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mapController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_requestingPermission) {
      _setupLocation();
    }
  }

  Future<void> _setupLocation() async {
    if (_requestingPermission) return;

    setState(() {
      _loading = true;
      _problem = _LocationProblem.none;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _problem = _LocationProblem.servicesDisabled;
        });
        return;
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        _requestingPermission = true;
        permission = await Geolocator.requestPermission();
        _requestingPermission = false;
      }

      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _problem = _LocationProblem.permissionDenied;
        });
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _problem = _LocationProblem.permissionDeniedForever;
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      _myLocation = LatLng(position.latitude, position.longitude);

      await _loadMySettings();
      await _saveMyLocation();
      await _loadSnapMapUsers();

      if (!mounted) return;

      setState(() => _loading = false);

      await _moveCameraToMe();
    } catch (error) {
      debugPrint('SNAP MAP LOCATION ERROR: $error');

      if (!mounted) return;

      setState(() {
        _loading = false;
        _problem = _LocationProblem.unknown;
      });
    }
  }

  Future<void> _handleLocationAction() async {
    final permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      final requested = await Geolocator.requestPermission();

      if (requested == LocationPermission.always ||
          requested == LocationPermission.whileInUse) {
        await _setupLocation();
        return;
      }
    }

    await Geolocator.openAppSettings();
  }

  Future<void> _loadMySettings() async {
    if (_uid.isEmpty) return;

    final snapshot = await _db.collection('users').doc(_uid).get();
    final data = snapshot.data() ?? {};

    final storedRadius = data['snapMapRadiusKm'];

    if (!mounted) return;

    setState(() {
      _mapSharingEnabled = data['snapMapSharingEnabled'] == true;

      if (storedRadius is num) {
        _radiusKm = storedRadius.toDouble().clamp(1, 500);
      }
    });
  }

  Future<void> _saveMyLocation() async {
    if (_uid.isEmpty || _myLocation == null) return;

    await _db.collection('users').doc(_uid).set({
      'snapMapSharingEnabled': _mapSharingEnabled,
      'snapMapVisibility': 'matchesOnly',
      'snapMapRadiusKm': _radiusKm.round(),
      'currentLocation': {
        'lat': _myLocation!.latitude,
        'lng': _myLocation!.longitude,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _db.collection('userLocations').doc(_uid).set({
      'userId': _uid,
      'lat': _myLocation!.latitude,
      'lng': _myLocation!.longitude,
      'visible': _mapSharingEnabled,
      'visibility': 'matchesOnly',
      'radiusKm': _radiusKm.round(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<List<String>> _loadMatchedUserIds() async {
    if (_uid.isEmpty) return <String>[];

    final matched = <String>{};

    final snapshot = await _db
        .collection('matches')
        .where('users', arrayContains: _uid)
        .get();

    for (final document in snapshot.docs) {
      final data = document.data();

      if (data['status'] != null && data['status'] != 'active') {
        continue;
      }

      final users = data['users'];

      if (users is Iterable) {
        for (final userId in users) {
          final id = userId.toString();

          if (id.isNotEmpty && id != _uid) {
            matched.add(id);
          }
        }
      }
    }

    return matched.toList();
  }

  Future<void> _loadSnapMapUsers() async {
    final myLocation = _myLocation;

    if (_uid.isEmpty || myLocation == null) return;

    final matchedIds = await _loadMatchedUserIds();

    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('me'),
        position: myLocation,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRose),
        infoWindow: InfoWindow(
          title: _mapSharingEnabled ? 'You are visible' : 'You are hidden',
          snippet: _mapSharingEnabled
              ? 'Matched users can see you on the map'
              : 'Turn on Snap Map sharing to appear',
        ),
      ),
    };

    final visibleMatches = <Map<String, dynamic>>[];

    for (final matchedId in matchedIds) {
      try {
        final locationSnapshot = await _db
            .collection('userLocations')
            .doc(matchedId)
            .get();

        final location = locationSnapshot.data();

        if (location == null) continue;
        if (location['visible'] != true) continue;
        if (location['visibility'] != 'matchesOnly') continue;

        final lat = (location['lat'] as num?)?.toDouble();
        final lng = (location['lng'] as num?)?.toDouble();

        if (lat == null || lng == null) continue;

        final distance = _distanceKm(
          myLocation.latitude,
          myLocation.longitude,
          lat,
          lng,
        );

        if (distance > _radiusKm) continue;

        final userSnapshot = await _db.collection('users').doc(matchedId).get();
        final user = userSnapshot.data() ?? {};

        final name = _firstText([
          user['displayName'],
          user['firstName'],
          'Matched user',
        ]);

        final userLocation = LatLng(lat, lng);

        visibleMatches.add({
          'id': matchedId,
          'name': name,
          'distanceKm': distance,
          'location': userLocation,
          'online': user['online'] == true || user['isOnline'] == true,
          'city': user['city']?.toString() ?? '',
        });

        markers.add(
          Marker(
            markerId: MarkerId(matchedId),
            position: userLocation,
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueViolet,
            ),
            infoWindow: InfoWindow(
              title: name,
              snippet: '${distance.toStringAsFixed(1)} km away',
            ),
            onTap: () => _focusUserOnMap(userLocation),
          ),
        );
      } catch (error) {
        debugPrint('SNAP MAP USER LOAD ERROR $matchedId: $error');
      }
    }

    visibleMatches.sort((a, b) {
      final aDistance = (a['distanceKm'] as num?)?.toDouble() ?? 999999;
      final bDistance = (b['distanceKm'] as num?)?.toDouble() ?? 999999;

      return aDistance.compareTo(bDistance);
    });

    if (!mounted) return;

    setState(() {
      _markers = markers;
      _visibleMatches = visibleMatches;
      _updateRadiusCircle();
    });
  }

  void _updateRadiusCircle() {
    final location = _myLocation;

    if (location == null) {
      _circles = {};
      return;
    }

    _circles = {
      Circle(
        circleId: const CircleId('snap_map_radius'),
        center: location,
        radius: _radiusKm * 1000,
        strokeWidth: 2,
        strokeColor: ZenyaColors.primary,
        fillColor: ZenyaColors.primary.withValues(alpha: 0.10),
      ),
    };
  }

  Future<void> _toggleMapSharing(bool value) async {
    if (_saving) return;

    setState(() {
      _saving = true;
      _mapSharingEnabled = value;
    });

    try {
      await _saveMyLocation();
      await _loadSnapMapUsers();

      _showMessage(
        value
            ? 'You are now visible to matched users on Snap Map.'
            : 'You are now hidden from the map.',
      );
    } catch (error) {
      debugPrint('SNAP MAP SHARING ERROR: $error');

      if (!mounted) return;

      setState(() {
        _mapSharingEnabled = !value;
      });

      _showMessage('Could not update map sharing.');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _applyRadius() async {
    try {
      await _saveMyLocation();
      await _loadSnapMapUsers();
      await _moveCameraToMe();

      _showMessage('Map radius updated to ${_radiusKm.round()} km.');
    } catch (error) {
      debugPrint('SNAP MAP RADIUS ERROR: $error');
      _showMessage('Could not update map radius.');
    }
  }

  Future<void> _refreshMap() async {
    await _setupLocation();
  }

  Future<void> _focusUserOnMap(LatLng location) async {
    final controller = _mapController;

    if (controller == null) return;

    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: location, zoom: 14),
      ),
    );
  }

  Future<void> _moveCameraToMe() async {
    final location = _myLocation;
    final controller = _mapController;

    if (location == null || controller == null) return;

    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: location, zoom: _zoomForRadius(_radiusKm)),
      ),
    );
  }

  double _distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const earthRadius = 6371.0;

    final dLat = _degreesToRadians(lat2 - lat1);
    final dLon = _degreesToRadians(lon2 - lon1);

    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) *
            cos(_degreesToRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    final c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return earthRadius * c;
  }

  double _degreesToRadians(double degrees) {
    return degrees * pi / 180;
  }

  double _zoomForRadius(double radiusKm) {
    if (radiusKm <= 3) return 13;
    if (radiusKm <= 10) return 11.5;
    if (radiusKm <= 25) return 10;
    if (radiusKm <= 50) return 9;
    if (radiusKm <= 100) return 8;
    return 7;
  }

  String _firstText(List<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';

      if (text.isNotEmpty) {
        return text;
      }
    }

    return '';
  }

  String get _problemTitle {
    switch (_problem) {
      case _LocationProblem.servicesDisabled:
        return 'Location services are off';
      case _LocationProblem.permissionDeniedForever:
        return 'Location access is blocked';
      case _LocationProblem.permissionDenied:
        return 'Location permission needed';
      case _LocationProblem.unknown:
        return 'Location unavailable';
      case _LocationProblem.none:
        return 'Location permission needed';
    }
  }

  String get _problemDescription {
    switch (_problem) {
      case _LocationProblem.servicesDisabled:
        return 'Turn on location services so Zenya can build your Snap Map.';
      case _LocationProblem.permissionDeniedForever:
        return 'Location permission has been blocked. Open Settings and allow location access for Zenya.';
      case _LocationProblem.permissionDenied:
        return 'Allow Zenya to use your location. You will only appear on the map after you enable Snap Map sharing.';
      case _LocationProblem.unknown:
        return 'Zenya could not get your current location. Check your GPS and try again.';
      case _LocationProblem.none:
        return 'Allow Zenya to use your location.';
    }
  }

  String get _problemButtonText {
    switch (_problem) {
      case _LocationProblem.servicesDisabled:
        return 'Open Location Settings';
      case _LocationProblem.permissionDeniedForever:
        return 'Open App Settings';
      case _LocationProblem.permissionDenied:
      case _LocationProblem.unknown:
      case _LocationProblem.none:
        return 'Allow Location';
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(backgroundColor: ZenyaColors.surface, content: Text(message)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final location = _myLocation;

    return Scaffold(
      backgroundColor: ZenyaColors.background,
      appBar: AppBar(
        title: const Text('Snap Map'),
        actions: [
          IconButton(
            onPressed: _refreshMap,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: ZenyaColors.primary),
            )
          : _problem != _LocationProblem.none || location == null
          ? _LocationPermissionView(
              title: _problemTitle,
              description: _problemDescription,
              buttonText: _problemButtonText,
              onAction: _handleLocationAction,
            )
          : Column(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(28),
                    ),
                    child: Stack(
                      children: [
                        GoogleMap(
                          initialCameraPosition: CameraPosition(
                            target: location,
                            zoom: _zoomForRadius(_radiusKm),
                          ),
                          myLocationEnabled: true,
                          myLocationButtonEnabled: true,
                          zoomControlsEnabled: false,
                          markers: _markers,
                          circles: _circles,
                          onMapCreated: (controller) async {
                            _mapController = controller;
                            await _moveCameraToMe();
                          },
                        ),
                        Positioned(
                          left: 16,
                          right: 16,
                          top: 16,
                          child: _PrivacyBanner(
                            visible: _mapSharingEnabled,
                            visibleCount: _visibleMatches.length,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_visibleMatches.isNotEmpty)
                  _NearbyUsersList(
                    users: _visibleMatches,
                    onTap: _focusUserOnMap,
                  ),
                _SnapMapControls(
                  radiusKm: _radiusKm,
                  sharingEnabled: _mapSharingEnabled,
                  saving: _saving,
                  onSharingChanged: _toggleMapSharing,
                  onRadiusChanged: (value) {
                    setState(() {
                      _radiusKm = value;
                      _updateRadiusCircle();
                    });
                  },
                  onRadiusSubmitted: _applyRadius,
                ),
              ],
            ),
    );
  }
}

class _PrivacyBanner extends StatelessWidget {
  const _PrivacyBanner({required this.visible, required this.visibleCount});

  final bool visible;
  final int visibleCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: ZenyaColors.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ZenyaColors.border),
        boxShadow: ZenyaShadows.soft,
      ),
      child: Row(
        children: [
          Icon(
            visible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            color: visible ? ZenyaColors.primary : ZenyaColors.textMuted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              visible
                  ? 'Visible to matched users · $visibleCount nearby'
                  : 'Ghost mode is on · matched users cannot see you',
              style: const TextStyle(
                color: ZenyaColors.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NearbyUsersList extends StatelessWidget {
  const _NearbyUsersList({required this.users, required this.onTap});

  final List<Map<String, dynamic>> users;
  final ValueChanged<LatLng> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 132,
      padding: const EdgeInsets.fromLTRB(18, 12, 0, 12),
      decoration: const BoxDecoration(
        color: ZenyaColors.background,
        border: Border(top: BorderSide(color: ZenyaColors.border)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: users.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final user = users[index];
          final location = user['location'];

          return GestureDetector(
            onTap: location is LatLng ? () => onTap(location) : null,
            child: Container(
              width: 210,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ZenyaColors.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: ZenyaColors.border),
                boxShadow: ZenyaShadows.soft,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user['name']?.toString() ?? 'Matched user',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: ZenyaColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    '${((user['distanceKm'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)} km away',
                    style: const TextStyle(
                      color: ZenyaColors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user['online'] == true ? 'Online now' : 'Matched user',
                    style: const TextStyle(
                      color: ZenyaColors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SnapMapControls extends StatelessWidget {
  const _SnapMapControls({
    required this.radiusKm,
    required this.sharingEnabled,
    required this.saving,
    required this.onSharingChanged,
    required this.onRadiusChanged,
    required this.onRadiusSubmitted,
  });

  final double radiusKm;
  final bool sharingEnabled;
  final bool saving;
  final ValueChanged<bool> onSharingChanged;
  final ValueChanged<double> onRadiusChanged;
  final VoidCallback onRadiusSubmitted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 26),
      decoration: const BoxDecoration(
        color: ZenyaColors.background,
        border: Border(top: BorderSide(color: ZenyaColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: sharingEnabled,
              activeTrackColor: ZenyaColors.primary,
              title: const Text(
                'Snap Map sharing',
                style: TextStyle(
                  color: ZenyaColors.text,
                  fontWeight: FontWeight.w900,
                ),
              ),
              subtitle: const Text(
                'Only matched users can see you when this is enabled.',
                style: TextStyle(color: ZenyaColors.textMuted),
              ),
              onChanged: saving ? null : onSharingChanged,
            ),
            const SizedBox(height: 8),
            Text(
              '${radiusKm.round()} km visibility radius',
              style: const TextStyle(
                color: ZenyaColors.text,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            Slider(
              value: radiusKm,
              min: 1,
              max: 500,
              divisions: 499,
              onChanged: onRadiusChanged,
              onChangeEnd: (_) => onRadiusSubmitted(),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: saving ? null : onRadiusSubmitted,
                icon: const Icon(Icons.map_rounded),
                label: const Text('Apply Map Settings'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationPermissionView extends StatelessWidget {
  const _LocationPermissionView({
    required this.title,
    required this.description,
    required this.buttonText,
    required this.onAction,
  });

  final String title;
  final String description;
  final String buttonText;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              color: ZenyaColors.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.location_off_rounded,
              color: ZenyaColors.primary,
              size: 44,
            ),
          ),
          const SizedBox(height: 22),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: ZenyaColors.text,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(color: ZenyaColors.textMuted, height: 1.5),
          ),
          const SizedBox(height: 26),
          FilledButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.my_location_rounded),
            label: Text(buttonText),
          ),
        ],
      ),
    );
  }
}
