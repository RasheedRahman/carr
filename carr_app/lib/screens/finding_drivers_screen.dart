import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/theme.dart';
import '../models/place.dart';
import '../services/api_service.dart';

class FindingDriversScreen extends StatefulWidget {
  final String initialCategory;
  final Place? initialPickup;
  final Place? initialDrop;

  const FindingDriversScreen({
    super.key,
    this.initialCategory = 'sedan',
    this.initialPickup,
    this.initialDrop,
  });

  @override
  State<FindingDriversScreen> createState() => _FindingDriversScreenState();
}

class _FindingDriversScreenState extends State<FindingDriversScreen> {
  static const _fallback = Place(
    label: 'Current location',
    subtitle: 'Bengaluru',
    lat: 12.9716,
    lng: 77.5946,
  );

  static const _categoryOrder = ['bike', 'auto', 'mini', 'sedan', 'suv'];

  late Place _pickup;
  late Place _drop;
  late String _category;
  String _resolvedRideType = 'local';

  bool _loading = true;
  String? _error;
  Map<String, Map<String, dynamic>> _estimates = {};
  Map<String, int> _availableCounts = {};
  List<Map<String, dynamic>> _drivers = [];
  String _sort = 'nearest';
  String? _bookedCategory;

  Map<String, dynamic>? _requestedRide;
  String? _rideId;
  String _status = 'searching';
  String _requestPayment = 'cash';
  DateTime? _expiresAt;
  int _secondsLeft = 0;
  Timer? _countdown;
  Timer? _poll;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;
  bool _navigated = false;
  bool _busy = false;
  bool _isAutoMatch = false;

  bool _scheduleMode = false;
  DateTime _scheduledAt = DateTime.now().add(const Duration(minutes: 30));
  String _schedulePayment = 'cash';
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _pickup = widget.initialPickup ?? _fallback;
    _drop = widget.initialDrop ?? _fallback;
    final initial = widget.initialCategory;
    _category = _categoryOrder.contains(initial) ? initial : 'sedan';
    _load();
  }

  @override
  void dispose() {
    _stopLive();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final estimate = await ApiService.estimateRide(
      pickupLat: _pickup.lat,
      pickupLng: _pickup.lng,
      dropLat: _drop.lat,
      dropLng: _drop.lng,
      rideType: 'auto',
      vehicleCategory: _category,
    );
    final estimateRideType = (estimate['ride_type'] ?? '').toString();
    final resolvedRideType =
        estimateRideType == 'city_to_city' ? 'city_to_city' : 'local';
    final nearbyResults = await Future.wait(
      _categoryOrder.map(
        (category) => ApiService.nearbyDrivers(
          pickupLat: _pickup.lat,
          pickupLng: _pickup.lng,
          dropLat: _drop.lat,
          dropLng: _drop.lng,
          rideType: resolvedRideType,
          vehicleCategory: category,
        ),
      ),
    );
    if (!mounted) return;
    final counts = <String, int>{};
    for (var i = 0; i < _categoryOrder.length; i++) {
      final result = nearbyResults[i];
      final rawCount = result['available_count'];
      final rawDrivers = result['drivers'];
      counts[_categoryOrder[i]] = rawCount is num
          ? rawCount.toInt()
          : rawDrivers is List
              ? rawDrivers.length
              : 0;
    }
    final selectedIndex = _categoryOrder.indexOf(_category);
    final selected =
        selectedIndex >= 0 ? nearbyResults[selectedIndex] : <String, dynamic>{};
    final drivers = <Map<String, dynamic>>[];
    final rawDrivers = selected['drivers'];
    if (rawDrivers is List) {
      for (final item in rawDrivers) {
        if (item is Map) drivers.add(item.cast<String, dynamic>());
      }
    }
    final error = estimate['error'] ?? selected['error'];
    setState(() {
      _estimates = {_category: estimate};
      _availableCounts = counts;
      _drivers = drivers;
      _loading = false;
      _resolvedRideType = resolvedRideType;
      _error = error?.toString();
    });
  }

  double get _baseFare {
    final fare = _estimates[_category]?['estimated_fare'];
    if (fare is num) return fare.toDouble();
    return _drivers.isNotEmpty
        ? ((_drivers.first['estimated_fare'] ?? 0) as num).toDouble()
        : 0;
  }

  Map<String, dynamic>? get _autoMatchDriver {
    if (_drivers.isEmpty) return null;
    final sorted = List<Map<String, dynamic>>.from(_drivers);
    sorted.sort((a, b) {
      final fareA = ((a['estimated_fare'] ?? 0) as num).toDouble();
      final fareB = ((b['estimated_fare'] ?? 0) as num).toDouble();
      final byFare = fareA.compareTo(fareB);
      if (byFare != 0) return byFare;
      return ((a['distance_km'] ?? 0) as num)
          .compareTo((b['distance_km'] ?? 0) as num);
    });
    return sorted.first;
  }

  String _vehicleAsset(String? category) {
    switch (category) {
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

  Map<String, dynamic>? get _estimateForDistance => _estimates[_category];

  List<Map<String, dynamic>> get _sortedDrivers {
    final result = List<Map<String, dynamic>>.from(_drivers);
    switch (_sort) {
      case 'cheapest':
        result.sort((a, b) => ((a['estimated_fare'] ?? 0) as num)
            .compareTo((b['estimated_fare'] ?? 0) as num));
        break;
      case 'rating':
        result.sort((a, b) =>
            ((b['rating'] ?? 0) as num).compareTo((a['rating'] ?? 0) as num));
        break;
      default:
        result.sort((a, b) => ((a['distance_km'] ?? 0) as num)
            .compareTo((b['distance_km'] ?? 0) as num));
    }
    return result;
  }

  Future<void> _startRequest({
    Map<String, dynamic>? driver,
    required double fare,
    required String payment,
    DateTime? scheduledFor,
    bool autoMatch = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ApiService.bookRide(
      pickup: _pickup.fullAddress,
      drop: _drop.fullAddress,
      pickupTitle: _pickup.title,
      dropTitle: _drop.title,
      pickupLat: _pickup.lat,
      pickupLng: _pickup.lng,
      dropLat: _drop.lat,
      dropLng: _drop.lng,
      rideType: _resolvedRideType,
      vehicleCategory: driver != null
          ? (driver['vehicle_category'] ?? 'sedan').toString()
          : _category,
      fare: fare,
      payment: payment,
      distanceKm: (_estimateForDistance?['distance_km'] as num?)?.toDouble(),
      durationMinutes:
          (_estimateForDistance?['duration_minutes'] as num?)?.toInt(),
      scheduledFor: scheduledFor,
      targetDriverId: driver?['id']?.toString(),
      offeredFare: driver != null ? fare : null,
      autoMatch: autoMatch,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _bookedCategory = driver != null
          ? (driver['vehicle_category'] ?? 'sedan').toString()
          : _category;
    });
    if (result['ride_id'] == null || result['error'] != null) {
      _showMessage(result['error']?.toString() ?? 'Could not book this ride');
      return;
    }
    if (scheduledFor != null) {
      setState(() {
        _scheduled = true;
        _requestedRide = result;
      });
      return;
    }
    setState(() {
      _requestedRide = result;
      _rideId = result['ride_id'].toString();
      _status = 'searching';
      _requestPayment = payment;
      _isAutoMatch = autoMatch;
      _expiresAt = _parseDate(result['dispatch_expires_at']);
      _secondsLeft = _remaining(_expiresAt);
    });
    _startLive(_rideId!);
  }

  DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    var text = value.toString();
    if (!text.endsWith('Z') && !RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(text)) {
      text = '${text}Z';
    }
    return DateTime.tryParse(text)?.toLocal();
  }

  int _remaining(DateTime? time) {
    if (time == null) return 45;
    final seconds = time.difference(DateTime.now()).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  void _startLive(String rideId) {
    _stopLive(keepRequest: true);
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _secondsLeft = _remaining(_expiresAt));
    });
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _syncRide());
    _connectSocket(rideId);
  }

  void _connectSocket(String rideId) {
    final token = ApiService.token;
    if (token == null || token.isEmpty) return;
    try {
      final channel = WebSocketChannel.connect(
        Uri.parse(ApiService.wsUrl('/ws/rides/$rideId?token=$token')),
      );
      _channel = channel;
      _socketSub = channel.stream.listen(
        (event) {
          try {
            final message = jsonDecode(event as String);
            if (message is Map && message['event'] == 'ride_update') {
              final data = message['data'];
              if (data is Map) {
                _applyRideUpdate(data.cast<String, dynamic>());
              }
            } else if (message is Map &&
                message['event'] == 'dispatch_update') {
              final data = message['data'];
              if (data is Map && data['expires_at'] != null) {
                setState(() {
                  _expiresAt = _parseDate(data['expires_at'].toString());
                  _secondsLeft = _remaining(_expiresAt);
                });
              }
            }
          } catch (_) {}
        },
        onError: (_) {
          _channel = null;
          _scheduleReconnect(rideId);
        },
        onDone: () {
          _channel = null;
          _scheduleReconnect(rideId);
        },
      );
      channel.sink.add('ping');
    } catch (_) {}
  }

  bool get _requestClosed => _status == 'cancelled' || _status == 'rejected';

  void _scheduleReconnect(String rideId) {
    if (!mounted || _navigated || _requestClosed || _rideId != rideId) return;
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted || _navigated || _requestClosed || _rideId != rideId) {
        return;
      }
      if (_channel == null) _connectSocket(rideId);
    });
  }

  Future<void> _syncRide() async {
    final rideId = _rideId;
    if (rideId == null || _navigated) return;
    final data = await ApiService.rideTracking(rideId);
    if (data != null && mounted) _applyRideUpdate(data);
  }

  void _applyRideUpdate(Map<String, dynamic> data) {
    if (!mounted || _navigated) return;
    final status = (data['status'] ?? '').toString();
    if (status == 'accepted') {
      _navigated = true;
      _stopLive(keepRequest: true);
      context.pushReplacement(
        Uri(
          path: '/tracking/${data['ride_id'] ?? _rideId}',
          queryParameters: {
            'pickup': _pickup.fullAddress,
            'drop': _drop.fullAddress,
          },
        ).toString(),
      );
      return;
    }
    if (status == 'cancelled' || status == 'rejected') {
      _stopLive(keepRequest: true);
      setState(() {
        _status = status;
        _secondsLeft = 0;
      });
      return;
    }
    setState(() {
      _status = status;
      if (status == 'pending') {
        final expiry = _parseDate(data['dispatch_expires_at']);
        if (expiry != null) _expiresAt = expiry;
      }
    });
  }

  void _stopLive({bool keepRequest = false}) {
    _socketSub?.cancel();
    _socketSub = null;
    _channel?.sink.close();
    _channel = null;
    _countdown?.cancel();
    _countdown = null;
    _poll?.cancel();
    _poll = null;
    if (!keepRequest && mounted) {
      _requestedRide = null;
      _rideId = null;
    }
  }

  Future<void> _cancelRequest() async {
    final rideId = _rideId;
    if (rideId == null || _busy) return;
    setState(() => _busy = true);
    final result = await ApiService.cancelRide(rideId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result['error'] != null) {
      _showMessage(result['error'].toString());
      return;
    }
    _stopLive();
    _resetToDrivers();
    _showMessage('Ride request cancelled');
  }

  void _resetToDrivers() {
    setState(() {
      _requestedRide = null;
      _rideId = null;
      _status = 'searching';
      _expiresAt = null;
      _secondsLeft = 0;
      _isAutoMatch = false;
    });
    _load();
  }

  Future<void> _showBookSheet(
    Map<String, dynamic>? driver,
    double suggestedFare,
  ) async {
    final choice = await showModalBottomSheet<_RequestChoice>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: CarrColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) => _BookOfferSheet(
        driver: driver,
        suggestedFare: suggestedFare,
      ),
    );
    if (choice == null || !mounted) return;
    await _startRequest(
      driver: driver,
      fare: choice.fare,
      payment: choice.payment,
    );
  }

  Widget _paymentChip(
    BuildContext context,
    String label,
    String value,
    String selected,
    ValueChanged<String> onSelected,
  ) {
    final active = value == selected;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      onSelected: (_) => onSelected(value),
      selectedColor: CarrColors.primary.withValues(alpha: 0.2),
      side: BorderSide(
        color: active ? CarrColors.primary : CarrColors.line(context),
      ),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w700,
        color: CarrColors.ink(context),
      ),
    );
  }

  Future<void> _scheduleRide() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().add(const Duration(minutes: 15)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (time == null || !mounted) return;
    final scheduled = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (scheduled.isBefore(DateTime.now().add(const Duration(minutes: 15)))) {
      _showMessage('Choose a time at least 15 minutes from now');
      return;
    }
    setState(() => _scheduledAt = scheduled);
    await _startRequest(
      fare: _baseFare,
      payment: _schedulePayment,
      scheduledFor: scheduled,
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final page =
        CarrColors.isDark(context) ? CarrColors.pageDark : CarrColors.pageLight;
    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(
        title: Text(
          _scheduleMode ? 'Schedule a ride' : 'Choose a driver',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: page,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: _scheduled
            ? _scheduledView(context)
            : _requestedRide != null
                ? _waitingView(context)
                : _driversView(context),
      ),
    );
  }

  Widget _driversView(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
        children: [
          _routeCard(context),
          const SizedBox(height: 12),
          _categoryRow(context),
          const SizedBox(height: 12),
          _modeRow(context),
          const SizedBox(height: 12),
          if (_scheduleMode) ...[
            _scheduleCard(context),
          ] else ...[
            _autoMatchCard(context),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Nearby drivers',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: CarrColors.ink(context),
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            _sortRow(context),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 50),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _messageCard(context, _error!, retry: _load)
            else if (_drivers.isEmpty)
              _messageCard(
                context,
                'No available drivers near you right now. Try refreshing in a moment.',
                retry: _load,
              )
            else
              ..._sortedDrivers.map((driver) => _driverCard(context, driver)),
          ],
        ],
      ),
    );
  }

  Widget _categoryRow(BuildContext context) {
    const categories = [
      ('bike', 'Bike'),
      ('auto', 'Auto'),
      ('mini', 'Mini'),
      ('sedan', 'Sedan'),
      ('suv', 'SUV'),
    ];
    return Row(
      children: categories.indexed.map((entry) {
        final index = entry.$1;
        final category = entry.$2;
        final selected = _category == category.$1;
        final count = _availableCounts[category.$1] ?? 0;
        final ink = CarrColors.ink(context);
        final hasDrivers = count > 0;
        return Expanded(
          child: Padding(
            padding:
                EdgeInsets.only(right: index == categories.length - 1 ? 0 : 8),
            child: AspectRatio(
              aspectRatio: 1,
              child: GestureDetector(
                onTap: _loading
                    ? null
                    : () {
                        if (selected) return;
                        setState(() => _category = category.$1);
                        _load();
                      },
                child: Container(
                  decoration: BoxDecoration(
                    color: selected
                        ? CarrColors.primary.withValues(alpha: 0.14)
                        : CarrColors.card(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected
                          ? CarrColors.primary
                          : CarrColors.line(context),
                      width: selected ? 1.6 : 1,
                    ),
                  ),
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 6, 2, 5),
                        child: Column(
                          children: [
                            Expanded(
                              child: Image.asset(
                                _vehicleAsset(category.$1),
                                width: double.infinity,
                                fit: BoxFit.contain,
                              ),
                            ),
                            Text(
                              category.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          height: 18,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: hasDrivers
                                ? CarrColors.success
                                : CarrColors.line(context),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            count > 99 ? '99+' : '$count',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: hasDrivers
                                  ? Colors.white
                                  : CarrColors.muted(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _modeRow(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _modeChip(
            context,
            'Ride now',
            Icons.bolt_rounded,
            !_scheduleMode,
            () => setState(() => _scheduleMode = false),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _modeChip(
            context,
            'Schedule',
            Icons.schedule_rounded,
            _scheduleMode,
            () => setState(() => _scheduleMode = true),
          ),
        ),
      ],
    );
  }

  Widget _modeChip(
    BuildContext context,
    String label,
    IconData icon,
    bool selected,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? CarrColors.primary.withValues(alpha: 0.18)
              : CarrColors.card(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? CarrColors.primary : CarrColors.line(context),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: CarrColors.ink(context)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: CarrColors.ink(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _routeCard(BuildContext context) {
    final line = CarrColors.line(context);
    final muted = CarrColors.muted(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: line),
      ),
      child: Column(
        children: [
          _placeRow(
            context,
            Icons.trip_origin_rounded,
            CarrColors.primary,
            'Pickup',
            _pickup.title,
            sub: _pickup.fullAddress,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 7),
            child: Container(
              width: 2,
              height: 16,
              color: line,
            ),
          ),
          _placeRow(
            context,
            Icons.location_on_rounded,
            CarrColors.danger,
            'Drop',
            _drop.title,
            sub: _drop.fullAddress,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CarrColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _resolvedRideType == 'city_to_city'
                      ? '${_category.toUpperCase()} • CITY TO CITY'
                      : '${_category.toUpperCase()} • LOCAL',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: CarrColors.primaryHover,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${(_estimateForDistance?['distance_km'] as num?)?.toStringAsFixed(1) ?? '—'} km • '
                '${(_estimateForDistance?['duration_minutes'] as num?)?.toStringAsFixed(0) ?? '—'} min',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _placeRow(
    BuildContext context,
    IconData icon,
    Color color,
    String label,
    String value, {
    String? sub,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: CarrColors.muted(context),
                ),
              ),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: CarrColors.ink(context),
                ),
              ),
              if (sub != null && sub.isNotEmpty && sub != value)
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 10, color: CarrColors.muted(context)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _scheduleCard(BuildContext context) {
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CarrColors.line(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ride later',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'We will auto-match an available driver near your pickup time.',
            style: TextStyle(fontSize: 12, color: muted),
          ),
          const SizedBox(height: 16),
          InkWell(
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: _scheduledAt,
                firstDate: DateTime.now().add(const Duration(minutes: 15)),
                lastDate: DateTime.now().add(const Duration(days: 30)),
              );
              if (date == null || !mounted || !context.mounted) return;
              final time = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(_scheduledAt),
              );
              if (time == null || !mounted || !context.mounted) return;
              setState(() {
                _scheduledAt = DateTime(
                  date.year,
                  date.month,
                  date.day,
                  time.hour,
                  time.minute,
                );
              });
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: CarrColors.line(context)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_month_rounded, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${_scheduledAt.day}/${_scheduledAt.month}/${_scheduledAt.year} at '
                      '${TimeOfDay.fromDateTime(_scheduledAt).format(context)}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: muted),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Payment',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: muted,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              _paymentChip(
                context,
                'Cash',
                'cash',
                _schedulePayment,
                (value) => setState(() => _schedulePayment = value),
              ),
              _paymentChip(
                context,
                'UPI',
                'upi',
                _schedulePayment,
                (value) => setState(() => _schedulePayment = value),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _busy ? null : _scheduleRide,
              style: ElevatedButton.styleFrom(
                backgroundColor: CarrColors.primary,
                foregroundColor: Colors.black,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Schedule ride',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _autoMatchCard(BuildContext context) {
    final muted = CarrColors.muted(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CarrColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CarrColors.primary.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: CarrColors.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.auto_awesome_rounded, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto-match me',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: CarrColors.ink(context),
                  ),
                ),
                Text(
                  'Cheapest and nearest available driver',
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    final best = _autoMatchDriver;
                    if (best == null) {
                      _showMessage(
                        'No available drivers near you right now. Try refreshing in a moment.',
                      );
                      return;
                    }
                    final payment = await _showAutoMatchSheet(context);
                    if (payment == null) return;
                    await _startRequest(
                      driver: best,
                      fare: ((best['estimated_fare'] ?? 0) as num).toDouble(),
                      payment: payment,
                      autoMatch: true,
                    );
                  },
            child: const Text(
              'Find',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Future<String?> _showAutoMatchSheet(BuildContext context) async {
    String payment = 'cash';
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: CarrColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Auto-match',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: CarrColors.ink(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'We will book the cheapest and nearest available driver.',
                    style: TextStyle(
                      fontSize: 12,
                      color: CarrColors.muted(context),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    children: [
                      _paymentChip(
                        context,
                        'Cash',
                        'cash',
                        payment,
                        (value) => setSheetState(() => payment = value),
                      ),
                      _paymentChip(
                        context,
                        'UPI',
                        'upi',
                        payment,
                        (value) => setSheetState(() => payment = value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context, payment),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CarrColors.primary,
                        foregroundColor: Colors.black,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: const Text(
                        'Request driver',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _sortRow(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _sortChip(context, 'Nearest', 'nearest'),
          const SizedBox(width: 8),
          _sortChip(context, 'Cheapest', 'cheapest'),
          const SizedBox(width: 8),
          _sortChip(context, 'Top rated', 'rating'),
        ],
      ),
    );
  }

  Widget _sortChip(BuildContext context, String label, String value) {
    final active = _sort == value;
    return GestureDetector(
      onTap: () => setState(() => _sort = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? CarrColors.primary.withValues(alpha: 0.18)
              : CarrColors.card(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? CarrColors.primary : CarrColors.line(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: CarrColors.ink(context),
          ),
        ),
      ),
    );
  }

  Widget _driverCard(BuildContext context, Map<String, dynamic> driver) {
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);
    final name = (driver['name'] ?? 'Driver').toString();
    final avatarUrl = driver['profile_picture_url']?.toString();
    final rating = ((driver['rating'] ?? 0) as num).toDouble();
    final distance = ((driver['distance_km'] ?? 0) as num).toDouble();
    final eta = ((driver['eta_minutes'] ?? 0) as num).toInt();
    final fare = ((driver['estimated_fare'] ?? 0) as num).toDouble();
    final category = (driver['vehicle_category'] ?? 'sedan').toString();
    final vehicle =
        '${driver['vehicle_type'] ?? ''} ${driver['vehicle_number'] ?? ''}'
            .trim();
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'D';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: CarrColors.primary.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  image: avatarUrl == null
                      ? null
                      : DecorationImage(
                          image: NetworkImage(avatarUrl),
                          fit: BoxFit.cover,
                        ),
                ),
                alignment: Alignment.center,
                child: avatarUrl == null
                    ? Text(
                        initial,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: ink,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: CarrColors.warning,
                        ),
                        Text(
                          rating.toStringAsFixed(1),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Image.asset(
                          _vehicleAsset(category),
                          width: 20,
                          height: 20,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            vehicle.isNotEmpty ? vehicle : 'Carr driver',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${fare.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                      color: ink,
                    ),
                  ),
                  Text(
                    '${distance.toStringAsFixed(1)} km • $eta min',
                    style: TextStyle(fontSize: 10, color: muted),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 11),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _busy ? null : () => _showBookSheet(driver, fare),
              style: ElevatedButton.styleFrom(
                backgroundColor: CarrColors.primary,
                foregroundColor: Colors.black,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              child: Text(
                'Book ₹${fare.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _waitingView(BuildContext context) {
    final ride = _requestedRide ?? {};
    final driverFare =
        ((ride['estimated_fare'] ?? _baseFare) as num).toDouble();
    final returning = _status == 'cancelled' || _status == 'rejected';
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    String? driverName;
    for (final item in _drivers) {
      if (item['id']?.toString() == ride['target_driver_id']?.toString()) {
        driverName = item['name']?.toString();
        break;
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 150),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: CarrColors.card(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: CarrColors.line(context)),
          ),
          child: Column(
            children: [
              if (returning) ...[
                const Icon(
                  Icons.event_busy_rounded,
                  size: 46,
                  color: CarrColors.danger,
                ),
                const SizedBox(height: 10),
                Text(
                  'Request closed',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _status == 'rejected'
                      ? 'The request was declined.'
                      : 'The driver declined or the offer expired.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _resetToDrivers,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CarrColors.primary,
                      foregroundColor: Colors.black,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Choose another driver',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ] else ...[
                SizedBox(
                  width: 58,
                  height: 58,
                  child: CircularProgressIndicator(
                    strokeWidth: 4,
                    color: CarrColors.primary,
                    backgroundColor: CarrColors.primary.withValues(alpha: 0.2),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _isAutoMatch
                      ? 'Finding the nearest and cheapest driver…'
                      : driverName == null
                          ? 'Finding your driver…'
                          : 'Waiting for $driverName…',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _secondsLeft > 0
                      ? 'Offer expires in ${_secondsLeft}s'
                      : 'Keeping your request open…',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: CarrColors.isDark(context)
                        ? CarrColors.pageDark
                        : const Color(0xFFF7F7F7),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Image.asset(
                            _vehicleAsset(_bookedCategory ?? 'sedan'),
                            width: 34,
                            height: 34,
                            fit: BoxFit.contain,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            (_bookedCategory ?? 'sedan').toUpperCase(),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const Spacer(),
                          _chip(
                              context,
                              Icons.payments_outlined,
                              _requestPayment.toUpperCase(),
                              CarrColors.warning),
                          const SizedBox(width: 12),
                          Text(
                            '₹${driverFare.toStringAsFixed(0)}',
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _leg(
                          context,
                          Icons.trip_origin_rounded,
                          CarrColors.primary,
                          'Pickup',
                          _pickup.title,
                          _pickup.fullAddress),
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Container(
                            width: 2,
                            height: 14,
                            color: CarrColors.line(context)),
                      ),
                      _leg(
                          context,
                          Icons.location_on_rounded,
                          CarrColors.danger,
                          'Drop',
                          _drop.title,
                          _drop.fullAddress),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _busy ? null : _cancelRequest,
                  child: const Text(
                    'Cancel request',
                    style: TextStyle(
                      color: CarrColors.danger,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _leg(BuildContext context, IconData icon, Color color, String label,
      String title, String address) {
    final muted = CarrColors.muted(context);
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 10),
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

  Widget _chip(BuildContext context, IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(BuildContext context, String label, String value,
      {String? sub}) {
    final muted = CarrColors.muted(context);
    final ink = CarrColors.ink(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 88,
          child: Text(
            label,
            style: TextStyle(fontSize: 11, color: muted),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              if (sub != null && sub.isNotEmpty && sub != value)
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 11,
                    color: muted,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _scheduledView(BuildContext context) {
    final ride = _requestedRide ?? {};
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: CarrColors.card(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: CarrColors.line(context)),
          ),
          child: Column(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: CarrColors.success.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.event_available_rounded,
                  color: CarrColors.success,
                  size: 30,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Ride scheduled',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'We will auto-match a nearby driver close to your pickup time.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: CarrColors.isDark(context)
                      ? CarrColors.pageDark
                      : const Color(0xFFF7F7F7),
                ),
                child: Column(
                  children: [
                    _summaryRow(
                      context,
                      'When',
                      '${_scheduledAt.day}/${_scheduledAt.month}/${_scheduledAt.year} • '
                          '${TimeOfDay.fromDateTime(_scheduledAt).format(context)}',
                    ),
                    const SizedBox(height: 8),
                    _leg(context, Icons.trip_origin_rounded, CarrColors.primary,
                        'Pickup', _pickup.title, _pickup.fullAddress),
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Container(
                          width: 2,
                          height: 14,
                          color: CarrColors.line(context)),
                    ),
                    _leg(context, Icons.location_on_rounded, CarrColors.danger,
                        'Drop', _drop.title, _drop.fullAddress),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _chip(context, Icons.payments_outlined,
                            _schedulePayment.toUpperCase(), CarrColors.warning),
                        const Spacer(),
                        Text(
                          '₹${((ride['estimated_fare'] ?? _baseFare) as num).toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => context.pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CarrColors.primary,
                    foregroundColor: Colors.black,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _messageCard(BuildContext context, String message,
      {required VoidCallback retry}) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CarrColors.line(context)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 40,
            color: CarrColors.muted(context),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: CarrColors.muted(context),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: retry,
            child: const Text(
              'Refresh',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestChoice {
  final double fare;
  final String payment;

  const _RequestChoice({required this.fare, required this.payment});
}

class _BookOfferSheet extends StatefulWidget {
  final Map<String, dynamic>? driver;
  final double suggestedFare;

  const _BookOfferSheet({
    required this.driver,
    required this.suggestedFare,
  });

  @override
  State<_BookOfferSheet> createState() => _BookOfferSheetState();
}

class _BookOfferSheetState extends State<_BookOfferSheet> {
  String _payment = 'cash';

  void _submit() {
    Navigator.of(context).pop(
      _RequestChoice(fare: widget.suggestedFare, payment: _payment),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    final driver = widget.driver;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Confirm your ride',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: ink,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            if (driver != null) ...[
              Text(
                '${driver['name']} • ${driver['vehicle_type']} ${driver['vehicle_number']}',
                style: TextStyle(fontSize: 13, color: muted),
              ),
              const SizedBox(height: 14),
            ],
            Text(
              'Fare',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: CarrColors.isDark(context)
                    ? CarrColors.pageDark
                    : const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '₹${widget.suggestedFare.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: ink,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Payment',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _sheetPaymentChip('Cash', 'cash', context),
                _sheetPaymentChip('UPI', 'upi', context),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CarrColors.primary,
                  foregroundColor: Colors.black,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Book this driver',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Your driver will be notified instantly',
                style: TextStyle(fontSize: 11, color: muted),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetPaymentChip(String label, String value, BuildContext context) {
    final active = value == _payment;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      onSelected: (_) => setState(() => _payment = value),
      selectedColor: CarrColors.primary.withValues(alpha: 0.2),
      side: BorderSide(
        color: active ? CarrColors.primary : CarrColors.line(context),
      ),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w700,
        color: CarrColors.ink(context),
      ),
    );
  }
}
