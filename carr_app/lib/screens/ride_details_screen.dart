import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../services/api_service.dart';

class RideDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> ride;
  const RideDetailsScreen({super.key, required this.ride});

  @override
  State<RideDetailsScreen> createState() => _RideDetailsScreenState();
}

class _RideDetailsScreenState extends State<RideDetailsScreen> {
  final MapController _mapController = MapController();
  final DraggableScrollableController _sheetController =
  DraggableScrollableController();
  bool _mapReady = false;
  List<List<double>> _remaining = [];
  List<List<double>> _travelled = [];
  List<List<double>> _approach = [];
  bool _routeLoading = true;
  double _sheetFraction = 0.55;
  Timer? _fitTimer;

  Map<String, dynamic> get r => widget.ride;

  @override
  void initState() {
    super.initState();
    _sheetController.addListener(_onSheetMoved);
    _loadRoute();
  }

  @override
  void dispose() {
    _fitTimer?.cancel();
    _sheetController.removeListener(_onSheetMoved);
    _sheetController.dispose();
    super.dispose();
  }

  void _onSheetMoved() {
    if (!_sheetController.isAttached) return;
    final size = _sheetController.size;
    if ((size - _sheetFraction).abs() < 0.005) return;
    _sheetFraction = size;
    _scheduleFit();
  }

  Future<void> _loadRoute() async {
    final id = r['id']?.toString();
    if (id == null || id.isEmpty) {
      setState(() => _routeLoading = false);
      return;
    }
    final res = await ApiService.rideRoute(id);
    if (!mounted || res == null) {
      if (mounted) setState(() => _routeLoading = false);
      return;
    }
    List<List<double>> pairs(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<List>()
          .where((p) => p.length >= 2)
          .map((p) => [(p[0] as num).toDouble(), (p[1] as num).toDouble()])
          .toList();
    }

    setState(() {
      _remaining = pairs(res['points'] ?? []);
      _travelled = pairs(res['travelled'] ?? []);
      _approach = pairs(res['approach'] ?? []);
      _routeLoading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleFit(delay: Duration.zero));
  }

  @override
  Widget build(BuildContext context) {
    final status = (r['status'] ?? '').toString();
    final progress = _progressIndex(status);
    final barColor = status == 'completed'
        ? CarrColors.success
        : status == 'cancelled'
        ? CarrColors.danger
        : CarrColors.brand(context);
    final pickupTitle =
    (r['pickup_title'] ?? r['pickup_location'] ?? '').toString();
    final dropTitle = (r['drop_title'] ?? r['drop_location'] ?? '').toString();
    final pickup = (r['pickup_location'] ?? '').toString();
    final drop = (r['drop_location'] ?? '').toString();
    final pickupLat = (r['pickup_lat'] as num?)?.toDouble();
    final pickupLng = (r['pickup_lng'] as num?)?.toDouble();
    final dropLat = (r['drop_lat'] as num?)?.toDouble();
    final dropLng = (r['drop_lng'] as num?)?.toDouble();
    final fare = ((r['final_fare'] ?? 0) as num).toDouble() > 0
        ? ((r['final_fare'] ?? 0) as num).toDouble()
        : ((r['estimated_fare'] ?? 0) as num).toDouble();
    final driverRaw = r['driver'];
    final driver = driverRaw is Map ? driverRaw.cast<String, dynamic>() : null;
    final driverName = (driver?['name'] ?? r['driver_name'] ?? '').toString();
    final driverAvatar = driver?['profile_picture_url']?.toString() ??
        r['driver_avatar']?.toString();
    final vehicle = [
      driver?['vehicle_type'],
      driver?['vehicle_number'] ?? r['driver_vehicle_number'],
    ].where((v) => v != null && v.toString().isNotEmpty).join(' • ');
    final driverRating = (driver?['rating'] as num?)?.toDouble() ??
        (r['driver_rating'] as num?)?.toDouble();
    final duration = (r['duration_minutes'] as num?)?.toInt();
    final payment = ((r['payment_method'] ?? 'cash') as String).toUpperCase();
    final rideType = (r['ride_type'] ?? 'local').toString() == 'local'
        ? 'Local'
        : 'City to City';
    final vehicleCategory = (r['vehicle_category'] ?? 'sedan').toString();

    LatLng? mapCenter;
    if (pickupLat != null && pickupLng != null) {
      mapCenter = LatLng(pickupLat, pickupLng);
    } else if (dropLat != null && dropLng != null) {
      mapCenter = LatLng(dropLat, dropLng);
    } else if (_travelled.isNotEmpty) {
      mapCenter = LatLng(_travelled.first[0], _travelled.first[1]);
    } else if (_remaining.isNotEmpty) {
      mapCenter = LatLng(_remaining.first[0], _remaining.first[1]);
    }
    final fitBounds = _cameraBounds(
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      dropLat: dropLat,
      dropLng: dropLng,
    );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          // Map
          Positioned.fill(
            child: mapCenter == null
                ? _routeLoading
                ? const Center(child: CircularProgressIndicator())
                : const Center(child: Text('Map unavailable'))
                : FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: mapCenter,
                initialZoom: 13,
                initialCameraFit: fitBounds != null
                    ? CameraFit.bounds(
                  bounds: fitBounds,
                  padding: _mapPadding(context),
                  maxZoom: 15,
                )
                    : null,
                onMapReady: () {
                  _mapReady = true;
                  _scheduleFit(delay: Duration.zero);
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.carr.app',
                  maxNativeZoom: 19,
                  maxZoom: 19,
                ),
                if (_travelled.length >= 2)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: _travelled
                          .map((p) => LatLng(p[0], p[1]))
                          .toList(),
                      color: const Color(0x88FFFFFF),
                      strokeWidth: 8,
                    ),
                    Polyline(
                      points: _travelled
                          .map((p) => LatLng(p[0], p[1]))
                          .toList(),
                      color: const Color(0xFF16A34A),
                      strokeWidth: 5,
                    ),
                  ]),
                if (_approach.length >= 2)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: _approach
                          .map((p) => LatLng(p[0], p[1]))
                          .toList(),
                      color: const Color(0xFF3B82F6),
                      strokeWidth: 4,
                      pattern: StrokePattern.dotted(spacingFactor: 2),
                    ),
                  ]),
                if (_remaining.length >= 2)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: _remaining
                          .map((p) => LatLng(p[0], p[1]))
                          .toList(),
                      color: const Color(0xFFEF4444),
                      strokeWidth: 4,
                      pattern: StrokePattern.dotted(spacingFactor: 2),
                    ),
                  ]),
                if (!_routeLoading &&
                    !_hasGeometry &&
                    pickupLat != null &&
                    pickupLng != null &&
                    dropLat != null &&
                    dropLng != null)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: [
                        LatLng(pickupLat, pickupLng),
                        LatLng(dropLat, dropLng),
                      ],
                      color: const Color(0xFF6B7280),
                      strokeWidth: 3,
                      pattern: StrokePattern.dashed(
                        segments: const [10, 8],
                      ),
                    ),
                  ]),
                MarkerLayer(markers: [
                  if (pickupLat != null && pickupLng != null)
                    Marker(
                      point: LatLng(pickupLat, pickupLng),
                      width: 36,
                      height: 36,
                      child: Image.asset('assets/my_location.png',
                          fit: BoxFit.contain),
                    ),
                  if (dropLat != null && dropLng != null)
                    Marker(
                      point: LatLng(dropLat, dropLng),
                      width: 36,
                      height: 48,
                      child: Image.asset(
                          'assets/destination_location_pin.png',
                          fit: BoxFit.contain),
                    ),
                ]),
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
            child: _statusChip(status),
          ),
          // Zoom controls
          Positioned(
            top: MediaQuery.of(context).padding.top + 108,
            right: 14,
            child: _zoomControls(),
          ),
          // Bottom sheet
          DraggableScrollableSheet(
            controller: _sheetController,
            initialChildSize: 0.55,
            minChildSize: 0.34,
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
                        color: CarrColors.line(context),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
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
                          backgroundImage:
                              driverAvatar != null ? NetworkImage(driverAvatar) : null,
                          onBackgroundImageError:
                              driverAvatar != null ? (_, __) {} : null,
                          child: driverAvatar == null
                              ? Text(
                            driverName.isNotEmpty
                                ? driverName.characters.first
                                .toUpperCase()
                                : '?',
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
                                driverName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              if (vehicle.isNotEmpty || driverRating != null)
                                Text(
                                  [
                                    if (vehicle.isNotEmpty) vehicle,
                                    if (driverRating != null)
                                      '★ ${driverRating.toStringAsFixed(1)}',
                                  ].join(' • '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: CarrColors.muted(context)),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Status pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: barColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: barColor.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: barColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _title(status, duration),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Trip card
                  _tripCard(
                    context,
                    rideId: (r['id'] ?? '').toString(),
                    status: status,
                    progress: progress,
                    barColor: barColor,
                    fare: fare,
                    payment: payment,
                    rideType: rideType,
                    pickupTitle: pickupTitle,
                    dropTitle: dropTitle,
                    pickup: pickup,
                    drop: drop,
                  ),
                  const SizedBox(height: 12),
                  // Ratings + feedback
                  _ratingsCard(context),
                  const SizedBox(height: 12),
                  // Fare breakdown
                  _fareBreakdown(context),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final p = Uri.encodeComponent(pickup);
                        final d = Uri.encodeComponent(drop);
                        context.push(
                          '/finding?category=$vehicleCategory&pickup=$p&drop=$d'
                              '&pLat=${pickupLat ?? 0}&pLng=${pickupLng ?? 0}'
                              '&dLat=${dropLat ?? 0}&dLng=${dropLng ?? 0}'
                              '&pickupTitle=${Uri.encodeComponent(pickupTitle.toString())}'
                              '&dropTitle=${Uri.encodeComponent(dropTitle.toString())}',
                        );
                      },
                      icon: const Icon(Icons.directions_car),
                      label: const Text('Book this route again'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CarrColors.primary,
                        foregroundColor: Colors.black,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
        _roundBtn(Icons.arrow_back, () => Navigator.of(context).maybePop()),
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
                'Ride Details',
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

  LatLngBounds? _cameraBounds({
    double? pickupLat,
    double? pickupLng,
    double? dropLat,
    double? dropLng,
  }) {
    final lats = <double>[];
    final lngs = <double>[];
    void add(double? lat, double? lng) {
      if (lat != null && lng != null) {
        lats.add(lat);
        lngs.add(lng);
      }
    }

    add(pickupLat, pickupLng);
    add(dropLat, dropLng);
    for (final p in _travelled) {
      add(p[0], p[1]);
    }
    for (final p in _remaining) {
      add(p[0], p[1]);
    }
    for (final p in _approach) {
      add(p[0], p[1]);
    }
    if (lats.isEmpty || lngs.isEmpty) return null;
    final minLat = lats.reduce((a, b) => a < b ? a : b);
    final maxLat = lats.reduce((a, b) => a > b ? a : b);
    final minLng = lngs.reduce((a, b) => a < b ? a : b);
    final maxLng = lngs.reduce((a, b) => a > b ? a : b);
    final bounds = LatLngBounds(LatLng(minLat, minLng), LatLng(maxLat, maxLng));
    if (minLat == maxLat && minLng == maxLng) return null;
    return bounds;
  }

  bool get _hasGeometry =>
      _travelled.length >= 2 ||
          _remaining.length >= 2 ||
          _approach.length >= 2;

  double? _coord(String key) => (widget.ride[key] as num?)?.toDouble();

  void _scheduleFit({Duration delay = const Duration(milliseconds: 150)}) {
    _fitTimer?.cancel();
    _fitTimer = Timer(delay, () {
      if (!mounted || !_mapReady) return;
      _fitMap();
    });
  }

  EdgeInsets _mapPadding(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final safeTop = MediaQuery.paddingOf(context).top;
    final top = safeTop + 104;
    final visibleBottom = math.max(0.0, height - top - 160);
    final sheetBottom = height * _sheetFraction + 20;
    return EdgeInsets.only(
      left: 40,
      right: 40,
      top: top,
      bottom: math.min(sheetBottom, visibleBottom),
    );
  }

  void _fitMap() {
    final b = _cameraBounds(
      pickupLat: _coord('pickup_lat'),
      pickupLng: _coord('pickup_lng'),
      dropLat: _coord('drop_lat'),
      dropLng: _coord('drop_lng'),
    );
    if (b == null) return;
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: b,
        padding: _mapPadding(context),
        maxZoom: 15,
      ),
    );
  }

  void _zoomBy(double delta) {
    if (!_mapReady) return;
    final camera = _mapController.camera;
    final zoom = (camera.zoom + delta).clamp(3.0, 19.0).toDouble();
    _mapController.move(camera.center, zoom);
  }

  Widget _zoomControls() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _zoomBtn(Icons.add_rounded, 'Zoom in', () => _zoomBy(1)),
        const SizedBox(height: 8),
        _zoomBtn(Icons.remove_rounded, 'Zoom out', () => _zoomBy(-1)),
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

  Widget _statusChip(String status) {
    final color = status == 'completed'
        ? CarrColors.success
        : status == 'cancelled'
        ? CarrColors.danger
        : CarrColors.brand(context);
    return Builder(builder: (context) {
      final line = CarrColors.line(context);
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
              status.replaceAll('_', ' ').toUpperCase(),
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

  int _progressIndex(String status) {
    switch (status) {
      case 'pending':
      case 'scheduled':
        return 1;
      case 'assigned':
      case 'accepted':
        return 2;
      case 'picked_up':
      case 'in_progress':
        return 3;
      case 'completed':
        return 4;
      default:
        return 0;
    }
  }

  String _title(String status, int? mins) {
    switch (status) {
      case 'scheduled':
        return 'Scheduled for later';
      case 'pending':
        return 'Finding your driver';
      case 'assigned':
      case 'accepted':
        return 'Driver on the way';
      case 'picked_up':
      case 'in_progress':
        return mins != null ? 'Arriving in ~$mins min' : 'On the trip';
      case 'completed':
        return 'Ride completed';
      case 'cancelled':
        return 'Ride was cancelled';
      default:
        return status.replaceAll('_', ' ').toUpperCase();
    }
  }

  Widget _tripCard(
      BuildContext context, {
        required String rideId,
        required String status,
        required int progress,
        required Color barColor,
        required double fare,
        required String payment,
        required String rideType,
        required String pickupTitle,
        required String dropTitle,
        required String pickup,
        required String drop,
      }) {
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(context),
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
                      'TRIP ID',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rideId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: status == 'completed'
                      ? CarrColors.success
                      : status == 'cancelled'
                      ? CarrColors.danger
                      : CarrColors.brand(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status.replaceAll('_', ' ').toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _progressDots(context, progress, barColor),
          const SizedBox(height: 18),
          _leg(context, Icons.trip_origin_rounded, CarrColors.primary, 'Pickup',
              pickupTitle, pickup, muted),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Container(width: 2, height: 12, color: line),
          ),
          _leg(context, Icons.location_on_rounded, CarrColors.danger, 'Drop',
              dropTitle, drop, muted),
          const SizedBox(height: 16),
          Divider(height: 1, color: line),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _kv(context, 'Distance',
                    '${distanceKm(context, r['distance_km'])}'),
              ),
              const SizedBox(width: 10),
              Expanded(child: _kv(context, 'Payment', payment)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _kv(context, 'Ride type', rideType)),
              const SizedBox(width: 10),
              Expanded(
                child: _kv(
                    context, 'Duration', _durationText(r['duration_minutes'])),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: line),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Total fare',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
              const Spacer(),
              Text(
                '₹${fare.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.4,
                  color: CarrColors.ink(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String distanceKm(BuildContext context, dynamic raw) {
    final km = (raw as num?)?.toDouble();
    return km != null ? '${km.toStringAsFixed(1)} km' : '—';
  }

  String _durationText(dynamic raw) {
    final mins = (raw as num?)?.toInt();
    return mins != null ? '$mins min' : '—';
  }

  Widget _progressDots(BuildContext context, int progress, Color barColor) {
    const steps = ['Requested', 'Accepted', 'On the way', 'Completed'];
    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          Builder(
            builder: (context) {
              final idx = i + 1;
              final filled = progress >= idx;
              return Column(
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled ? barColor : CarrColors.line(context),
                    ),
                    child: filled && idx == 4
                        ? const Icon(Icons.check, size: 13, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    steps[i],
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: filled
                          ? CarrColors.ink(context)
                          : CarrColors.muted(context),
                    ),
                  ),
                ],
              );
            },
          ),
          if (i < steps.length - 1)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 14),
                color: progress > i + 1 ? barColor : CarrColors.line(context),
              ),
            ),
        ],
      ],
    );
  }

  Widget _leg(BuildContext context, IconData icon, Color color, String label,
      String title, String address, Color muted) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 15, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w600, color: muted)),
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
              if (address != title)
                Text(address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: muted)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kv(BuildContext context, String label, String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CarrColors.line(context).withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: CarrColors.muted(context),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: CarrColors.ink(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ratingsCard(BuildContext context) {
    final muted = CarrColors.muted(context);
    final youRated = r['driver_rating_given'];
    final driverRatedYou = r['customer_rating_given'];
    final yourReview = (r['driver_review'] ?? '').toString();
    final theirReview = (r['customer_review'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ratings',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          if (youRated != null)
            _ratingRow(
                context, 'You rated', youRated is num ? youRated.toInt() : 0),
          if (driverRatedYou != null)
            _ratingRow(context, 'Driver rated you',
                driverRatedYou is num ? driverRatedYou.toInt() : 0),
          if (yourReview.isNotEmpty)
            _reviewQuote(context, 'Your review', yourReview),
          if (theirReview.isNotEmpty)
            _reviewQuote(context, 'Driver’s review', theirReview),
          if (youRated == null &&
              driverRatedYou == null &&
              yourReview.isEmpty &&
              theirReview.isEmpty)
            Text('No ratings yet',
                style: TextStyle(fontSize: 12, color: muted)),
        ],
      ),
    );
  }

  Widget _ratingRow(BuildContext context, String label, int stars) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(label,
              style: TextStyle(fontSize: 12, color: CarrColors.muted(context))),
          const Spacer(),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(5, (i) {
              return Icon(
                i < stars ? Icons.star : Icons.star_border,
                size: 16,
                color: CarrColors.warning,
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _reviewQuote(BuildContext context, String label, String text) {
    final muted = CarrColors.muted(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.format_quote, size: 16, color: muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '"$text"',
              style: TextStyle(
                  fontSize: 12, fontStyle: FontStyle.italic, color: muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fareBreakdown(BuildContext context) {
    final breakdown = r['fare_breakdown'];
    if (breakdown is! Map || breakdown.isEmpty) return const SizedBox.shrink();
    double toDouble(dynamic v) => (v as num?)?.toDouble() ?? 0;
    final base = toDouble(breakdown['base_fare']);
    final distance = toDouble(breakdown['distance_fare']);
    final time = toDouble(breakdown['time_fare']);
    final surge = toDouble(breakdown['surge_multiplier']);
    final subtotal = toDouble(breakdown['subtotal']);
    final taxes = toDouble(breakdown['taxes']);
    final total = toDouble(breakdown['total_fare']);
    final line = CarrColors.line(context);
    final muted = CarrColors.muted(context);
    final rows = <List<dynamic>>[
      ['Base fare', base],
      ['Distance', distance],
      ['Time', time],
      if (surge > 1)
        [
          'Surge ×${surge.toStringAsFixed(1)}',
          subtotal - base - distance - time
        ],
      ['Taxes', taxes],
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Fare breakdown',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ...rows.where((e) => (e[1] as double).abs() > 0.009).map(
                (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Text(e[0] as String,
                      style: TextStyle(fontSize: 12, color: muted)),
                  const Spacer(),
                  Text('₹${(e[1] as double).toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
          Divider(height: 16, color: line),
          Row(
            children: [
              const Text('Total',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
              const Spacer(),
              Text('₹${total.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900)),
            ],
          ),
        ],
      ),
    );
  }
}