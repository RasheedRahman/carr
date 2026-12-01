import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../presentation/blocs/tracking/tracking_bloc.dart';
import '../core/theme.dart';
import '../services/api_service.dart';
import '../services/crash_detector.dart';
import '../widgets/driver_live_video.dart';

class RideTrackingScreen extends StatefulWidget {
  final String rideId;
  final String? pickup;
  final String? drop;

  const RideTrackingScreen({
    super.key,
    required this.rideId,
    this.pickup,
    this.drop,
  });

  @override
  State<RideTrackingScreen> createState() => _RideTrackingScreenState();
}

class _RideTrackingScreenState extends State<RideTrackingScreen> {
  final MapController _mapController = MapController();
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();
  double _sheetFraction = 0.52;
  bool _mapReady = false;
  bool _fitted = false;
  bool _routeFitted = false;
  bool _loading = true;
  bool _cancelling = false;
  bool _paying = false;
  String? _error;
  String? _lastNote;
  int _lastShareRequestId = 0;
  Map<String, dynamic>? _tracking;
  CrashDetector? _crashDetector;
  bool _crashDialogOpen = false;
  bool _accidentSent = false;
  bool _accidentSending = false;

  @override
  void initState() {
    super.initState();
    context.read<TrackingBloc>().add(LoadTracking(widget.rideId));
  }

  @override
  void dispose() {
    _crashDetector?.stop();
    _crashDetector = null;
    _sheetController.removeListener(_onSheetMoved);
    _sheetController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _onSheetMoved() {
    if (!_sheetController.isAttached) return;
    final size = _sheetController.size;
    if ((size - _sheetFraction).abs() < 0.005) return;
    _sheetFraction = size;
  }

  bool get _isTerminal {
    final status = _tracking?['status']?.toString();
    return status == 'completed' || status == 'cancelled';
  }

  List<LatLng> _latLngList(dynamic raw) {
    if (raw is! List) return const [];
    final result = <LatLng>[];
    for (final item in raw) {
      if (item is List && item.length >= 2) {
        final lat = item[0];
        final lng = item[1];
        if (lat is num && lng is num) {
          result.add(LatLng(lat.toDouble(), lng.toDouble()));
        }
      }
    }
    return result;
  }

  List<LatLng> get _routePoints => _latLngList(_tracking?['route_points']);

  List<LatLng> get _travelledPoints =>
      _latLngList(_tracking?['travelled_points']);

  List<LatLng> get _approachPoints =>
      _latLngList(_tracking?['approach_points']);

  List<LatLng> get _points {
    final data = _tracking;
    if (data == null) return [];
    final points = <LatLng>[];
    void add(dynamic lat, dynamic lng) {
      if (lat is num && lng is num) {
        points.add(LatLng(lat.toDouble(), lng.toDouble()));
      }
    }

    add(data['pickup_lat'], data['pickup_lng']);
    add(data['drop_lat'], data['drop_lng']);
    add(data['driver_lat'], data['driver_lng']);
    points.addAll(_approachPoints);
    points.addAll(_travelledPoints);
    points.addAll(_routePoints);
    return points;
  }

  void _fitCamera() {
    if (!_mapReady) return;
    final points = _points;
    if (points.isEmpty) return;
    if (points.length == 1) {
      _mapController.move(points.first, 15);
      return;
    }
    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        padding: const EdgeInsets.all(56),
        maxZoom: 15,
      ),
    );
  }

  void _cancel() {
    setState(() => _cancelling = true);
    context.read<TrackingBloc>().add(CancelTracking(widget.rideId));
  }

  double get _payAmount {
    final data = _tracking;
    if (data == null) return 0;
    final finalFare = (data['final_fare'] ?? 0) as num;
    if (finalFare > 0) return finalFare.toDouble();
    return ((data['estimated_fare'] ?? 0) as num).toDouble();
  }

  void _payNow() {
    setState(() => _paying = true);
    context.read<TrackingBloc>().add(PayRideEvent(widget.rideId));
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _showShareDialog(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Share trip'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Anyone with this link can follow the ride live.',
              style: TextStyle(
                fontSize: 12.5,
                color: CarrColors.muted(dialogContext),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: CarrColors.line(dialogContext).withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                url,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Trip link copied')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy'),
          ),
          FilledButton.icon(
            onPressed: () {
              final box = dialogContext.findRenderObject() as RenderBox?;
              final origin = box != null && box.hasSize
                  ? box.localToGlobal(Offset.zero) & box.size
                  : null;
              Navigator.pop(dialogContext);
              SharePlus.instance.share(ShareParams(
                text: 'Follow my Carr ride live: $url',
                subject: 'Carr trip',
                sharePositionOrigin: origin,
              ));
            },
            icon: const Icon(Icons.share_rounded, size: 18),
            label: const Text('Share'),
          ),
        ],
      ),
    );
  }

  void _sendSos() {
    final rideId = widget.rideId;
    final tracking = _tracking;
    final lat = tracking?['driver_lat'] ?? tracking?['pickup_lat'];
    final lng = tracking?['driver_lng'] ?? tracking?['pickup_lng'];
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Send SOS'),
        content: const Text('Send emergency alert for this ride?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(c);
              context.read<TrackingBloc>().add(SendSosEvent(
                    rideId: rideId,
                    lat: lat is num ? lat.toDouble() : null,
                    lng: lng is num ? lng.toDouble() : null,
                  ));
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }

  void _shareLink() {
    context.read<TrackingBloc>().add(CreateShareLinkEvent(widget.rideId));
  }

  /// Arms the accelerometer/GPS crash detector only while the rider is
  /// actually inside the vehicle, and disarms it when the trip ends.
  void _syncCrashDetection(String? status) {
    final riding = status == 'picked_up' || status == 'in_progress';
    if (riding) {
      if (_crashDetector == null && !_accidentSent && !_crashDialogOpen) {
        final detector = CrashDetector(onCrashSuspected: _onCrashSuspected);
        _crashDetector = detector;
        detector.start();
      }
    } else {
      _crashDetector?.stop();
      _crashDetector = null;
    }
  }

  void _onCrashSuspected(CrashEvent event) {
    if (!mounted || _crashDialogOpen || _accidentSent) return;
    _crashDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _crashDialogOpen = false;
        return;
      }
      _showCrashCountdown(event);
    });
  }

  Future<void> _showCrashCountdown(CrashEvent event) async {
    var secondsLeft = 15;
    Timer? ticker;
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          ticker ??= Timer.periodic(const Duration(seconds: 1), (timer) {
            if (secondsLeft <= 1) {
              timer.cancel();
              if (Navigator.canPop(dialogContext)) {
                Navigator.pop(dialogContext);
              }
              _crashDialogOpen = false;
              _sendAccident(event);
              return;
            }
            HapticFeedback.heavyImpact();
            setDialogState(() => secondsLeft -= 1);
          });
          return AlertDialog(
            icon: const Icon(Icons.car_crash_rounded,
                color: CarrColors.danger, size: 40),
            title: const Text('Possible accident'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'We detected a sudden impact and a stop. '
                  'Sending an alert to Carr dispatch in $secondsLeft seconds.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 14),
                Text(
                  '$secondsLeft',
                  style: const TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    color: CarrColors.danger,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  ticker?.cancel();
                  Navigator.pop(dialogContext);
                  _crashDialogOpen = false;
                  // Not a crash — keep watching in case a real one follows.
                  _syncCrashDetection('picked_up');
                },
                child: const Text("I'm OK"),
              ),
              FilledButton.icon(
                onPressed: () {
                  ticker?.cancel();
                  Navigator.pop(dialogContext);
                  _crashDialogOpen = false;
                  _sendAccident(event);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: CarrColors.danger,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.warning_rounded, size: 18),
                label: const Text('Send alert now'),
              ),
            ],
          );
        },
      ),
    );
    ticker?.cancel();
    _crashDialogOpen = false;
  }

  Future<void> _sendAccident(CrashEvent event) async {
    if (_accidentSent || _accidentSending) return;
    setState(() => _accidentSending = true);
    final result = await ApiService.reportAccident(
      widget.rideId,
      lat: event.lat,
      lng: event.lng,
      speedBeforeKmh: event.speedBeforeKmh,
      speedAfterKmh: event.speedAfterKmh,
      impactG: event.impactG,
    );
    _crashDetector?.stop();
    _crashDetector = null;
    if (!mounted) return;
    final failed = result['error'] != null;
    setState(() {
      _accidentSending = false;
      _accidentSent = !failed;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(failed
            ? 'Could not reach dispatch (${result['error']}). Use SOS.'
            : 'Accident alert sent to Carr dispatch.'),
        backgroundColor: failed ? CarrColors.danger : CarrColors.success,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  void _showRatingDialog() {
    final tracking = _tracking;
    if (tracking == null) return;
    int selectedRating = 0;
    String? commentText = '';
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Rate your ride'),
        content: StatefulBuilder(
          builder: (sc, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final star = i + 1;
                  return IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 44,
                    ),
                    icon: Icon(
                      star <= selectedRating ? Icons.star : Icons.star_border,
                      color: CarrColors.warning,
                      size: 30,
                    ),
                    onPressed: () => setState(() => selectedRating = star),
                  );
                }),
              ),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(hintText: 'Comment'),
                maxLines: 2,
                onChanged: (v) => commentText = v,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(c);
              context.read<TrackingBloc>().add(SubmitRating(
                    rating: selectedRating > 0 ? selectedRating : 5,
                    comment: commentText?.trim().isNotEmpty == true
                        ? commentText
                        : null,
                  ));
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final line = CarrColors.line(context);
    final dark = CarrColors.isDark(context);
    final points = _points;
    final driver = _tracking?['driver'] as Map?;
    final status = _tracking?['status']?.toString() ?? 'pending';
    final active = status == 'pending' || status == 'accepted';
    final activeOrTrip = status == 'accepted' ||
        status == 'picked_up' ||
        status == 'in_progress';

    final eta = (_tracking?['eta_minutes'] as num?)?.toInt();
    final distanceRemaining =
        (_tracking?['distance_remaining_km'] as num?)?.toDouble();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });

    return BlocListener<TrackingBloc, TrackingState>(
      listener: (context, state) {
        if (state is TrackingLoading) {
          setState(() {
            _loading = true;
            _error = null;
          });
        } else if (state is TrackingLoaded) {
          setState(() {
            _tracking = state.data;
            _loading = false;
            _cancelling = false;
            _paying = false;
            _error = state.actionError;
          });
          _syncCrashDetection(state.data['status']?.toString());
          if (state.notice != null && state.notice != _lastNote) {
            _lastNote = state.notice;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.notice!),
                  backgroundColor: state.actionError != null
                      ? CarrColors.danger
                      : CarrColors.success,
                  duration: const Duration(seconds: 3),
                ),
              );
            });
          }
          if (state.shareUrl != null &&
              state.shareRequestId > _lastShareRequestId) {
            _lastShareRequestId = state.shareRequestId;
            WidgetsBinding.instance.addPostFrameCallback(
                (_) => _showShareDialog(context, state.shareUrl!));
          }
          if (!_fitted) {
            _fitted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera());
          } else if (!_routeFitted && _routePoints.length >= 2) {
            _routeFitted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera());
          }
        } else if (state is TrackingFailure) {
          setState(() {
            _loading = false;
            _cancelling = false;
            _error = state.message;
          });
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Stack(
          children: [
            // Map
            Positioned.fill(
              child: points.isEmpty
                  ? Container(
                      color: CarrColors.card(context),
                      alignment: Alignment.center,
                      child: _loading
                          ? const CircularProgressIndicator()
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.map_outlined,
                                    size: 42, color: CarrColors.muted(context)),
                                const SizedBox(height: 10),
                                Text(
                                  'Waiting for location data...',
                                  style: TextStyle(
                                      color: CarrColors.muted(context)),
                                ),
                              ],
                            ),
                    )
                  : FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: points.first,
                        initialZoom: 14,
                        maxZoom: 18,
                        backgroundColor: CarrColors.card(context),
                        onMapReady: () {
                          _mapReady = true;
                          _fitCamera();
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.carr.app',
                          maxNativeZoom: 19,
                          maxZoom: 19,
                          retinaMode: RetinaMode.isHighDensity(context),
                          tileBuilder: dark ? darkModeTileBuilder : null,
                        ),
                        if (_approachPoints.length >= 2 ||
                            _travelledPoints.length >= 2 ||
                            _routePoints.length >= 2)
                          PolylineLayer(
                            polylines: [
                              if (_approachPoints.length >= 2)
                                Polyline(
                                  points: _approachPoints,
                                  strokeWidth: 4,
                                  color: CarrColors.info,
                                  pattern: const StrokePattern.dotted(
                                    spacingFactor: 2,
                                  ),
                                ),
                              if (_travelledPoints.length >= 2)
                                Polyline(
                                  points: _travelledPoints,
                                  strokeWidth: 5,
                                  color: CarrColors.success,
                                  borderStrokeWidth: 1,
                                  borderColor: Colors.white,
                                ),
                              if (_routePoints.length >= 2)
                                Polyline(
                                  points: _routePoints,
                                  strokeWidth: 4,
                                  color: CarrColors.danger,
                                  pattern: const StrokePattern.dotted(
                                    spacingFactor: 2,
                                  ),
                                ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            if (_tracking?['pickup_lat'] != null &&
                                _tracking?['pickup_lng'] != null)
                              _imageMarker(
                                LatLng(
                                  (_tracking!['pickup_lat'] as num).toDouble(),
                                  (_tracking!['pickup_lng'] as num).toDouble(),
                                ),
                                'assets/my_location.png',
                              ),
                            if (_tracking?['drop_lat'] != null &&
                                _tracking?['drop_lng'] != null)
                              _imageMarker(
                                LatLng(
                                  (_tracking!['drop_lat'] as num).toDouble(),
                                  (_tracking!['drop_lng'] as num).toDouble(),
                                ),
                                'assets/destination_location_pin.png',
                                alignment: Alignment.topCenter,
                                size: 48,
                              ),
                            if (_tracking?['driver_lat'] != null &&
                                _tracking?['driver_lng'] != null)
                              _imageMarker(
                                LatLng(
                                  (_tracking!['driver_lat'] as num).toDouble(),
                                  (_tracking!['driver_lng'] as num).toDouble(),
                                ),
                                _vehicleAsset(
                                  _tracking?['driver']?['vehicle_category'],
                                ),
                                size: 52,
                              ),
                          ],
                        ),
                        Positioned(
                          bottom: MediaQuery.of(context).padding.bottom + 120,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: CarrColors.card(context)
                                  .withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '© OpenStreetMap contributors',
                              style: TextStyle(
                                fontSize: 9,
                                color: CarrColors.muted(context),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            // Floating top bar (above the map)
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 14,
              right: 14,
              child: _topBar(context),
            ),
            // Status chip on the map
            Positioned(
              top: MediaQuery.of(context).padding.top + 60,
              left: 14,
              child: _statusChip(context, status, eta),
            ),
            if (_tracking?['stream_active'] == true)
              Positioned(
                top: MediaQuery.of(context).padding.top + 104,
                left: 14,
                child: _liveCameraChip(context),
              ),
            // Zoom controls
            Positioned(
              top: MediaQuery.of(context).padding.top + 108,
              right: 14,
              child: _zoomControls(context),
            ),
            // Bottom sheet
            DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: 0.52,
              minChildSize: 0.32,
              maxChildSize: 0.94,
              builder: (context, scrollCtrl) => Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x26000000),
                      blurRadius: 16,
                      offset: Offset(0, -3),
                    ),
                  ],
                ),
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: line,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_error != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: CarrColors.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: CarrColors.danger),
                        ),
                      ),
                    if (_error == null) ...[
                      // Driver row
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: _cardDeco(context),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor:
                                  CarrColors.primary.withValues(alpha: 0.2),
                              backgroundImage: driver?['profile_picture_url'] !=
                                      null
                                  ? NetworkImage(
                                      driver!['profile_picture_url'].toString())
                                  : null,
                              onBackgroundImageError:
                                  driver?['profile_picture_url'] != null
                                      ? (_, __) {}
                                      : null,
                              child: driver?['profile_picture_url'] == null
                                  ? Text(
                                      (driver?['name'] ?? 'D')
                                          .toString()
                                          .characters
                                          .first
                                          .toUpperCase(),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Driver',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: CarrColors.mutedLight),
                                  ),
                                  Text(
                                    (driver?['name'] ?? 'Driver').toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    '${driver?['vehicle_type'] ?? ''} • ${driver?['vehicle_number'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: CarrColors.muted(context)),
                                  ),
                                ],
                              ),
                            ),
                            if (driver?['rating'] != null)
                              Row(
                                children: [
                                  const Icon(Icons.star,
                                      size: 15, color: CarrColors.warning),
                                  const SizedBox(width: 2),
                                  Text(
                                    '${driver?['rating']}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // ETA + distance card (live)
                      if (eta != null || distanceRemaining != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: _cardDeco(context, radius: 16),
                          child: Row(
                            children: [
                              Icon(Icons.route_outlined,
                                  size: 18, color: CarrColors.brand(context)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  [
                                    if (eta != null) 'ETA $eta min',
                                    if (distanceRemaining != null)
                                      '$distanceRemaining km remaining',
                                  ].join(' • '),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      // PIN card (while pin unverified & ride accepted)
                      if (_tracking?['ride_pin'] != null)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: CarrColors.accent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color:
                                    CarrColors.accent.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.lock_outline,
                                  size: 18, color: CarrColors.brand(context)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Ride PIN',
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${_tracking?['ride_pin']}',
                                      style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 2),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_tracking?['ride_pin'] != null)
                        const SizedBox(height: 12),
                      // Pickup/drop info
                      Row(
                        children: [
                          Expanded(
                            child: _Info(
                              label: 'Pickup',
                              value: (_tracking?['pickup_title'] ??
                                      _tracking?['pickup_location'] ??
                                      '—')
                                  .toString(),
                              sub: (_tracking?['pickup_title'] ?? '')
                                          .toString()
                                          .trim()
                                          .isNotEmpty &&
                                      (_tracking?['pickup_location'] ?? '') !=
                                          (_tracking?['pickup_title'] ?? '')
                                  ? _tracking!['pickup_location']?.toString()
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _Info(
                              label: 'Drop',
                              value: (_tracking?['drop_title'] ??
                                      _tracking?['drop_location'] ??
                                      '—')
                                  .toString(),
                              sub: (_tracking?['drop_title'] ?? '')
                                          .toString()
                                          .trim()
                                          .isNotEmpty &&
                                      (_tracking?['drop_location'] ?? '') !=
                                          (_tracking?['drop_title'] ?? '')
                                  ? _tracking!['drop_location']?.toString()
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_tracking?['awaiting_payment'] == true &&
                          !_isTerminal) ...[
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _paying ? null : _payNow,
                            icon: const Icon(Icons.payment_rounded, size: 18),
                            label: Text(
                              _paying
                                  ? 'Paying...'
                                  : 'Pay Now · ₹${_payAmount.toStringAsFixed(0)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: CarrColors.primary,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_accidentSent) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: CarrColors.danger.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: CarrColors.danger.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.car_crash_rounded,
                                  color: CarrColors.danger, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Accident alert sent. Carr dispatch has '
                                  'your ride and location.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: CarrColors.danger,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      // SOS / Share
                      if (activeOrTrip)
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _sendSos,
                                icon:
                                    const Icon(Icons.warning_rounded, size: 18),
                                label: const Text('SOS'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: CarrColors.danger,
                                  side: BorderSide(
                                      color: CarrColors.danger
                                          .withValues(alpha: 0.5)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _shareLink,
                                icon: const Icon(Icons.share_rounded, size: 18),
                                label: const Text('Share trip'),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(color: line),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (kDebugMode && activeOrTrip) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () {
                            final t = _tracking;
                            _onCrashSuspected(CrashEvent(
                              impactG: 4.6,
                              speedBeforeKmh: 42,
                              speedAfterKmh: 2,
                              lat: (t?['driver_lat'] as num?)?.toDouble(),
                              lng: (t?['driver_lng'] as num?)?.toDouble(),
                            ));
                          },
                          icon: const Icon(Icons.bug_report_outlined, size: 16),
                          label: const Text('Simulate crash (debug)'),
                        ),
                      ],
                      if (activeOrTrip) const SizedBox(height: 12),
                      // Cancel while pending/active
                      if (active)
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _cancelling ? null : _cancel,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: CarrColors.danger,
                              side: BorderSide(
                                  color:
                                      CarrColors.danger.withValues(alpha: 0.5)),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                                _cancelling ? 'Cancelling...' : 'Cancel ride'),
                          ),
                        ),
                      // After completion, show Done + rating
                      if (_isTerminal) ...[
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => context.go('/'),
                            style: ElevatedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text('Done'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_tracking?['driver_rating_given'] == null)
                          TextButton.icon(
                            onPressed: _showRatingDialog,
                            icon: const Icon(Icons.star_outline_rounded,
                                color: CarrColors.warning),
                            label: const Text('Rate your driver'),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            // DraggableScrollableSheet is inside Stack; no other overlays
          ],
        ),
      ),
    );
  }

  BoxDecoration _cardDeco(BuildContext context, {double radius = 20}) =>
      BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: CarrColors.line(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black
                .withValues(alpha: CarrColors.isDark(context) ? 0.28 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      );

  Widget _topBar(BuildContext context) {
    return Row(
      children: [
        _roundBtn(Icons.arrow_back, _goBack),
        Expanded(
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x26000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: const Text(
                'Live Tracking',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF171717),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 44),
      ],
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback onTap) {
    return Container(
      width: 44,
      height: 44,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, color: const Color(0xFF171717), size: 22),
      ),
    );
  }

  Widget _liveCameraChip(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showDriverLiveVideo(context, rideId: widget.rideId),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: CarrColors.danger,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.videocam_rounded, size: 15, color: Colors.white),
              SizedBox(width: 6),
              Text(
                'Driver live',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusChip(BuildContext context, String status, int? eta) {
    final label = status.replaceAll('_', ' ').toUpperCase();
    final line = CarrColors.line(context);
    return Builder(builder: (context) {
      final color = status == 'completed'
          ? CarrColors.success
          : status == 'cancelled'
              ? CarrColors.danger
              : CarrColors.brand(context);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              eta != null ? '$label • ETA $eta min' : label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
                color: CarrColors.brandLight,
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _zoomControls(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _zoomBtn(
            Icons.add,
            'Zoom in',
            () => _mapController.move(
                  _mapController.camera.center,
                  _mapController.camera.zoom + 1,
                )),
        const SizedBox(height: 8),
        _zoomBtn(
            Icons.remove,
            'Zoom out',
            () => _mapController.move(
                  _mapController.camera.center,
                  _mapController.camera.zoom - 1,
                )),
        const SizedBox(height: 8),
        _zoomBtn(Icons.center_focus_strong, 'Recenter', _fitCamera),
      ],
    );
  }

  Widget _zoomBtn(IconData icon, String tooltip, VoidCallback onTap) {
    return Container(
      width: 40,
      height: 40,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: const Color(0xFF171717), size: 20),
      ),
    );
  }

  String _vehicleAsset(dynamic category) {
    switch (category?.toString()) {
      case 'bike':
        return 'assets/bike_from_top.png';
      case 'auto':
        return 'assets/auto_from_top.png';
      case 'mini':
        return 'assets/mini_from_top.png';
      case 'suv':
        return 'assets/suv_from_top.png';
      default:
        return 'assets/sedan_from_top.png';
    }
  }

  Marker _imageMarker(
    LatLng point,
    String asset, {
    Alignment alignment = Alignment.center,
    double size = 44,
  }) {
    return Marker(
      point: point,
      width: size,
      height: size,
      alignment: alignment,
      child: Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
      ),
    );
  }
}

class _Info extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  const _Info({required this.label, required this.value, this.sub});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: CarrColors.muted(context)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        if (sub != null && sub!.isNotEmpty && sub != value)
          Text(
            sub!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: CarrColors.muted(context)),
          ),
      ],
    );
  }
}
