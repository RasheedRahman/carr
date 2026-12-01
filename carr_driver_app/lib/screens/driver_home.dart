import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:livekit_client/livekit_client.dart';

import '../core/theme.dart';
import '../presentation/blocs/driver/driver_bloc.dart';
import '../presentation/widgets/skeleton_wrapper.dart';
import '../widgets/banner_carousel.dart';
import '../widgets/location_gate_sheet.dart';
import '../services/api_service.dart';
import '../services/live_stream_service.dart';
import '../services/ride_alert_service.dart';

const double kPickupStartRadiusMeters = kReleaseMode ? 200.0 : 1000000000.0;

class DriverHome extends StatefulWidget {
  const DriverHome({super.key});

  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  late final DriverBloc _bloc;
  String? _permissionError;
  StreamSubscription<Position>? _locationSub;
  Timer? _ticker;
  Timer? _pendingTimer;
  bool _autoShareTried = false;
  bool _statsLoading = true;
  List<dynamic> _banners = [];
  bool _trackingLoaded = false;
  int _onlineSeconds = 0;
  DateTime? _onlineSessionStart;
  late final AppLifecycleListener _lifecycle;
  final Set<String> _rejected = <String>{};
  List<Map<String, dynamic>> _completed = [];
  int _lastActiveCount = 0;

  bool _locationGateShown = false;
  bool _locationGateResolved = false;
  bool? _ratesReady;

  @override
  void initState() {
    super.initState();
    _bloc = context.read<DriverBloc>();
    _bloc.add(const RefreshDriver());
    _loadStats();
    _loadBanners();
    _loadOnlineTracking();
    _checkRatesReady();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybeShowLocationGate(),
    );
    _lifecycle = AppLifecycleListener(
      onPause: _closeOnlineSession,
      onDetach: _closeOnlineSession,
      onResume: _resumeOnlineSession,
    );
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final state = _bloc.state;
      if (state is DriverReady &&
          (state.pendingRides.isNotEmpty || state.isOnline)) {
        setState(() {});
      }
    });
    _pendingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      final state = _bloc.state;
      if (state is DriverReady &&
          state.isOnline &&
          !_bloc.isRealtimeConnected) {
        _bloc.add(const RefreshPendingRides());
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pendingTimer?.cancel();
    _locationSub?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    _bloc.add(const RefreshDriver());
    await Future.wait([
      Future<void>.delayed(const Duration(milliseconds: 400)),
      _loadStats(),
    ]);
  }

  Future<void> _checkRatesReady() async {
    final value = await DriverApiService.ratesComplete();
    if (mounted) setState(() => _ratesReady = value);
  }

  Future<void> _loadBanners() async {
    final banners = await DriverApiService.getBanners();
    if (mounted) setState(() => _banners = banners);
  }

  /// Driver opened home with GPS or permission off: explain and offer to fix.
  /// Once per app open; the Online toggle still enforces it.
  Future<void> _maybeShowLocationGate() async {
    if (_locationGateShown || !mounted) return;
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      final permission = await Geolocator.checkPermission();
      final granted = permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
      if (serviceOn && granted) {
        setState(() => _locationGateResolved = true);
        return;
      }
      if (!mounted) return;
      _locationGateShown = true;
      await showLocationGateSheet(context);
      if (!mounted) return;
      setState(() => _locationGateResolved = true);
      final state = _bloc.state;
      if (state is DriverReady && state.isOnline) {
        final grantedAfter = await Geolocator.checkPermission();
        final onAfter = await Geolocator.isLocationServiceEnabled();
        final ok = grantedAfter == LocationPermission.whileInUse ||
            grantedAfter == LocationPermission.always;
        if (onAfter && ok && _locationSub == null) {
          _startLocationSharing();
        }
      }
    } catch (_) {}
  }

  Future<void> _loadStats() async {
    if (DriverApiService.driverId == null) return;
    final rides = await DriverApiService.completedRides();
    if (!mounted) return;
    final completed =
        rides.whereType<Map>().map((r) => r.cast<String, dynamic>()).toList()
          ..sort((a, b) {
            final left = _parseTime(a['completed_at']) ?? DateTime(1970);
            final right = _parseTime(b['completed_at']) ?? DateTime(1970);
            return right.compareTo(left);
          });
    setState(() {
      _completed = completed;
      _statsLoading = false;
    });
  }

  String _dayKey(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }

  Future<void> _loadOnlineTracking() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _dayKey(DateTime.now());
    final storedDay = prefs.getString('driver_online_day');
    final seconds =
        storedDay == today ? prefs.getInt('driver_online_seconds') ?? 0 : 0;
    if (!mounted) return;
    setState(() {
      _onlineSeconds = seconds;
      _trackingLoaded = true;
    });
    final state = _bloc.state;
    if (state is DriverReady) _syncOnlineTracking(state.isOnline);
  }

  Future<void> _saveOnlineTracking() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('driver_online_seconds', _onlineSeconds);
    await prefs.setString('driver_online_day', _dayKey(DateTime.now()));
  }

  void _syncOnlineTracking(bool online) {
    if (!_trackingLoaded) return;
    if (online && _onlineSessionStart == null) {
      _onlineSessionStart = DateTime.now();
    } else if (!online && _onlineSessionStart != null) {
      _onlineSeconds +=
          DateTime.now().difference(_onlineSessionStart!).inSeconds;
      _onlineSessionStart = null;
      _saveOnlineTracking();
    }
  }

  void _closeOnlineSession() {
    final start = _onlineSessionStart;
    if (start == null) return;
    _onlineSeconds += DateTime.now().difference(start).inSeconds;
    _onlineSessionStart = null;
    _saveOnlineTracking();
  }

  void _resumeOnlineSession() {
    if (!_trackingLoaded) return;
    final state = _bloc.state;
    if (state is DriverReady && state.isOnline && _onlineSessionStart == null) {
      setState(() => _onlineSessionStart = DateTime.now());
    }
  }

  int get _todayOnlineSeconds {
    var seconds = _onlineSeconds;
    final start = _onlineSessionStart;
    if (start != null) seconds += DateTime.now().difference(start).inSeconds;
    return seconds;
  }

  String _formatOnlineHours(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    return '${hours}h ${minutes}m';
  }

  DateTime? _parseTime(dynamic value) {
    final raw = value?.toString();
    if (raw == null || raw.isEmpty) return null;
    final hasZone = raw.endsWith('Z') || raw.contains('+');
    return DateTime.tryParse(hasZone ? raw : '${raw}Z')?.toLocal();
  }

  bool _isToday(DateTime value) {
    final now = DateTime.now();
    return value.year == now.year &&
        value.month == now.month &&
        value.day == now.day;
  }

  double _fareOf(Map<String, dynamic> ride) =>
      ((ride['final_fare'] ?? ride['estimated_fare'] ?? 0) as num).toDouble();

  int _secondsLeft(Map<String, dynamic> ride) {
    final expires = _parseTime(ride['dispatch_expires_at']);
    if (expires == null) {
      return ((ride['seconds_left'] as num?) ?? 0).toInt();
    }
    final seconds = expires.difference(DateTime.now()).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  Future<bool> _startLocationSharing() async {
    if (_locationSub != null) return true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          setState(
            () => _permissionError =
                'Turn on location services to share live location.',
          );
        }
        return false;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(
            () => _permissionError =
                'Location permission is required to go online.',
          );
        }
        return false;
      }

      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      _bloc.add(SharePosition(current.latitude, current.longitude));

      _locationSub = Geolocator.getPositionStream(
        locationSettings: _backgroundLocationSettings(),
      ).listen(
        (position) {
          _bloc.add(SharePosition(position.latitude, position.longitude));
        },
        onError: (_) {},
      );
      if (mounted) setState(() => _permissionError = null);
      return true;
    } catch (_) {
      if (mounted) {
        setState(
          () => _permissionError = 'Could not start live location sharing.',
        );
      }
      return false;
    }
  }

  void _stopLocationSharing() {
    _locationSub?.cancel();
    _locationSub = null;
  }

  /// Location settings that keep the driver online in the background: an iOS
  /// background-capable `CLLocationManager` session, or an Android foreground
  /// service with an ongoing notification. Either one keeps the isolate alive
  /// so ride offers keep arriving (and ringing) while the app is minimised.
  LocationSettings _backgroundLocationSettings() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        activityType: ActivityType.automotiveNavigation,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        intervalDuration: const Duration(seconds: 10),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Carr Driver is online',
          notificationText:
              'Sharing your location and listening for ride requests.',
          notificationChannelName: 'Online status',
          notificationIcon:
              AndroidResource(name: 'ic_launcher', defType: 'mipmap'),
          enableWakeLock: true,
          setOngoing: true,
          color: CarrColors.primary,
        ),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );
  }

  Future<void> _toggleOnline(bool value) async {
    if (value) {
      if (_ratesReady == false) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Save your rates to start receiving bookings.'),
            action: SnackBarAction(
              label: 'Set rates',
              onPressed: () => context.go('/rates'),
            ),
          ),
        );
        return;
      }
      final started = await _startLocationSharing();
      if (!started) return;
    } else {
      _stopLocationSharing();
    }
    _autoShareTried = true;
    _bloc.add(ToggleOnline(value));
  }

  void _accept(dynamic ride) {
    final id = (ride as Map)['id']?.toString();
    if (id != null) RideAlertService.instance.suppress(id);
    _bloc.add(AcceptRide(ride.cast<String, dynamic>()));
  }

  Future<void> _navigate(double lat, double lng, String label) async {
    final googleUrl =
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving';
    final candidates = <Uri>[
      if (kIsWeb)
        Uri.parse(googleUrl)
      else if (defaultTargetPlatform == TargetPlatform.iOS) ...[
        Uri.parse('maps://?daddr=$lat,$lng&dirflg=d'),
        Uri.parse(googleUrl),
      ] else ...[
        Uri.parse('google.navigation:q=$lat,$lng&mode=d'),
        Uri.parse('geo:$lat,$lng?q=$lat,$lng($label)'),
        Uri.parse(googleUrl),
      ],
    ];
    for (final uri in candidates) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Could not open maps')),
      );
    }
  }

  void _complete(Map<String, dynamic> ride) {
    _confirmCashThenComplete(ride);
  }

  Future<void> _confirmCashThenComplete(Map<String, dynamic> ride) async {
    final payment =
        (ride['payment_method'] ?? 'cash').toString().toLowerCase();
    if (payment == 'cash') {
      final finalFare = ((ride['final_fare'] ?? 0) as num).toDouble();
      final fare = finalFare > 0
          ? finalFare
          : ((ride['estimated_fare'] ?? 0) as num).toDouble();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Collect cash'),
          content: Text(
            'Did you collect ₹${fare.toStringAsFixed(0)} from the customer?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Not yet'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Yes, collected'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    _bloc.add(CompleteRide(ride));
  }

  Future<void> _verifyPin(Map<String, dynamic> ride) async {
    final controller = TextEditingController();
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Enter ride PIN'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(hintText: '4-digit PIN'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(c);
              if (controller.text.length == 4) {
                final error = await DriverApiService.verifyRidePin(
                  ride['id']?.toString() ?? '',
                  controller.text,
                );
                if (!mounted) return;
                if (error != null) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(
                      content: Text(error),
                      backgroundColor: CarrColors.danger,
                      duration: const Duration(seconds: 4),
                    ),
                  );
                } else {
                  _bloc.add(RidePinVerified(Map<String, dynamic>.from(ride)));
                }
              }
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<DriverBloc, DriverState>(
      listener: (context, state) {
        if (state is DriverReady) {
          final activeCount = state.activeRides.length;
          if (_lastActiveCount > 0 && activeCount == 0) {
            _loadStats();
            _loadBanners();
          }
          _lastActiveCount = activeCount;
          _syncOnlineTracking(state.isOnline);
          if (state.driver != null && _statsLoading) _loadStats();
          if (state.notice != null) {
            final notice = state.notice!;
            _bloc.add(const ClearDriverNotice());
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(
                  content: Text(notice),
                  backgroundColor: CarrColors.success,
                ),
              );
            });
          }
          if (state.isOnline && _locationSub == null && !_autoShareTried) {
            if (_locationGateResolved) {
              _autoShareTried = true;
              _startLocationSharing();
            }
          }
          if (!state.isOnline) {
            _stopLocationSharing();
            _autoShareTried = false;
          }
        }
      },
      builder: (context, state) {
        final ready = state is DriverReady ? state : null;
        final loading = state is DriverLoading || state is DriverInitial;
        final driver = ready?.driver;
        final activeRides =
            ready?.activeRides ?? const <Map<String, dynamic>>[];
        final isOnline = ready?.isOnline ?? false;
        final error = ready?.error ??
            _permissionError ??
            (state is DriverFailure ? state.message : null);
        final name = (driver?['name'] ?? 'Driver').toString();
        final avatarUrl = driver?['profile_picture_url']?.toString();
        final approval = (driver?['approval_status'] ?? 'approved').toString();
        final rating = (driver?['rating'] as num?)?.toDouble();
        final pending = (ready?.pendingRides ?? const [])
            .whereType<Map>()
            .map((r) => r.cast<String, dynamic>())
            .where((r) => !_rejected.contains(r['id']?.toString()))
            .toList();
        final todayRides = _completed.where((r) {
          final time = _parseTime(r['completed_at']);
          return time != null && _isToday(time);
        }).toList();
        final now = DateTime.now();
        final weekRides = _completed.where((r) {
          final time = _parseTime(r['completed_at']);
          return time != null &&
              !time.isAfter(now) &&
              now.difference(time).inDays < 7;
        }).toList();
        final todayEarned = todayRides.fold<double>(
          0,
          (sum, r) => sum + _fareOf(r),
        );
        final weekEarned = weekRides.fold<double>(
          0,
          (sum, r) => sum + _fareOf(r),
        );

        if (ready != null && approval != 'approved') {
          return _pendingApprovalScaffold(context, name, avatarUrl);
        }

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                      child: _topSection(context, name, avatarUrl),
                    ),
                    const SizedBox(height: 14),
                    if (error != null) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          error,
                          style: const TextStyle(
                            color: CarrColors.danger,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (activeRides.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _activeRidesCard(
                          context,
                          activeRides,
                          driver,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_ratesReady == false)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: CarrColors.warning.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: CarrColors.warning.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.rate_review_outlined,
                                  color: CarrColors.warning, size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Save your rates to start receiving bookings.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: CarrColors.ink(context),
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => context.go('/rates'),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  backgroundColor: CarrColors.warning,
                                  foregroundColor: Colors.black,
                                ),
                                child: const Text(
                                  'Set rates',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (loading || pending.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _requestsCard(
                          context,
                          pending: pending,
                          loading: loading,
                          isOnline: isOnline,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _earningsCard(
                        context,
                        online: isOnline,
                        loading: loading || _statsLoading,
                        todayEarned: todayEarned,
                        todayTrips: todayRides.length,
                        onlineSeconds: _todayOnlineSeconds,
                      ),
                    ),
                    if (_banners.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: BannerCarousel(banners: _banners),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _todayRides(context, todayRides),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _weekCard(
                        context,
                        earned: weekEarned,
                        trips: weekRides.length,
                        rating: rating,
                      ),
                    ),
                    const SizedBox(height: 110),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _pendingApprovalScaffold(
    BuildContext context,
    String name,
    String? avatarUrl,
  ) {
    final muted = CarrColors.muted(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(
                  color: CarrColors.primary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.hourglass_top_rounded,
                  size: 48,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 28),
              Text(
                'Waiting for approval',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  color: CarrColors.ink(context),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Hi $name, Carr is verifying your profile and vehicle details. '
                'Once approved you will start receiving ride requests.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.5, color: muted),
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _bloc.add(const RefreshDriver()),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: CarrColors.ink(context),
                        side: BorderSide(color: CarrColors.line(context)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Refresh status',
                          style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topSection(BuildContext context, String name, String? avatarUrl) {
    final ink = CarrColors.ink(context);
    final initial =
        name.trim().isEmpty ? 'D' : name.trim().substring(0, 1).toUpperCase();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          right: -50,
          top: 50,
          child: IgnorePointer(
            child: Image.asset(
              'assets/home_screen_top_car.png',
              width: 250,
              fit: BoxFit.contain,
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: CarrColors.primary,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.local_taxi_rounded,
                    color: Colors.black,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CaRR Driver',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: ink,
                      ),
                    ),
                    Transform.translate(
                      offset: const Offset(0, 1),
                      child: Text(
                        'Comfortable at rides & rate',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.0,
                          color: ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                _circleButton(
                  context,
                  icon: Icons.notifications_none_rounded,
                  badge: true,
                  onTap: () {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(content: Text('No new notifications')),
                    );
                  },
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => context.go('/profile'),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: CarrColors.card(context),
                      shape: BoxShape.circle,
                      border: Border.all(color: CarrColors.line(context)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: avatarUrl == null
                        ? Center(
                            child: Text(
                              initial,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: ink,
                              ),
                            ),
                          )
                        : Image.network(
                            avatarUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Center(
                              child: Text(
                                initial,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 30),
            Padding(
              padding: const EdgeInsets.only(left: 15),
              child: SizedBox(
                width: 200,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ready to',
                      style: TextStyle(
                        fontSize: 34,
                        height: 1.05,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                        color: ink,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(
                            text: 'drive',
                            style: TextStyle(
                              fontSize: 34,
                              height: 1.1,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                              color: CarrColors.primary,
                            ),
                          ),
                          TextSpan(
                            text: '?',
                            style: TextStyle(
                              fontSize: 34,
                              height: 1.1,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: 86,
                      height: 6,
                      decoration: BoxDecoration(
                        color: CarrColors.primary,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _circleButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onTap,
    bool badge = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: CarrColors.card(context),
              shape: BoxShape.circle,
              border: Border.all(color: CarrColors.line(context)),
            ),
            child: Icon(icon, size: 22, color: CarrColors.ink(context)),
          ),
          if (badge)
            Positioned(
              right: 9,
              top: 9,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: CarrColors.danger,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: CarrColors.card(context),
                    width: 1.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _earningsCard(
    BuildContext context, {
    required bool online,
    required bool loading,
    required double todayEarned,
    required int todayTrips,
    required int onlineSeconds,
  }) {
    final card = Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: CarrColors.line(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: CarrColors.isDark(context) ? 0.3 : 0.07,
            ),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                "Today's Earnings",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: CarrColors.muted(context),
                ),
              ),
              const Spacer(),
              Tooltip(
                message: online ? 'Tap to go offline' : 'Tap to go online',
                child: GestureDetector(
                  onTap: () => _toggleOnline(!online),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (online ? CarrColors.online : CarrColors.offline)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          online
                              ? Icons.toggle_on_rounded
                              : Icons.toggle_off_rounded,
                          size: 20,
                          color: online
                              ? CarrColors.online
                              : CarrColors.muted(context),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          online ? 'Online' : 'Offline',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: online
                                ? CarrColors.online
                                : CarrColors.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '₹${todayEarned.toStringAsFixed(0)}',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
              color: CarrColors.ink(context),
            ),
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: _metric(
                  context,
                  'Completed rides',
                  '$todayTrips',
                ),
              ),
              _metricDivider(context),
              Expanded(
                child: _metric(
                  context,
                  'Online hours',
                  _formatOnlineHours(onlineSeconds),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return SkeletonWrapper(
      loading: loading,
      skeletonChild: card,
      child: card,
    );
  }

  Widget _metric(BuildContext context, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: CarrColors.muted(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: CarrColors.ink(context),
          ),
        ),
      ],
    );
  }

  Widget _metricDivider(BuildContext context) {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      color: CarrColors.line(context),
    );
  }

  Widget _countPill(BuildContext context, int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: CarrColors.line(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count new',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: CarrColors.muted(context),
        ),
      ),
    );
  }

  Widget _requestsCard(
    BuildContext context, {
    required List<Map<String, dynamic>> pending,
    required bool loading,
    required bool isOnline,
  }) {
    final seconds = pending
        .map(_secondsLeft)
        .fold<int?>(null, (acc, s) => acc == null || s < acc ? s : acc);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: CarrColors.line(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: CarrColors.isDark(context) ? 0.3 : 0.07,
            ),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Ride requests',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: CarrColors.muted(context),
                ),
              ),
              const Spacer(),
              if (seconds != null && seconds > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: CarrColors.line(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timer_outlined,
                          size: 12, color: CarrColors.mutedLight),
                      const SizedBox(width: 3),
                      Text(
                        '${seconds}s',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: CarrColors.muted(context),
                        ),
                      ),
                    ],
                  ),
                ),
              if (seconds != null && seconds > 0 && pending.isNotEmpty)
                const SizedBox(width: 6),
              if (pending.isNotEmpty) _countPill(context, pending.length),
            ],
          ),
          const SizedBox(height: 14),
          SkeletonWrapper(
            loading: loading,
            skeletonChild: Column(
              children: [
                _requestTile(
                    context,
                    {
                      'id': 'skeleton-1',
                      'pickup_location': 'Pickup location',
                      'drop_location': 'Drop location',
                      'estimated_fare': 0,
                      'customer_name': 'Customer',
                      'dispatch_expires_at': null,
                    },
                    false),
                const SizedBox(height: 10),
                _requestTile(
                    context,
                    {
                      'id': 'skeleton-2',
                      'pickup_location': 'Pickup location',
                      'drop_location': 'Drop location',
                      'estimated_fare': 0,
                      'customer_name': 'Customer',
                      'dispatch_expires_at': null,
                    },
                    false),
              ],
            ),
            child: pending.isEmpty
                ? _emptyRequests(context)
                : Column(
                    children: [
                      for (var i = 0; i < pending.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 20,
                            color: CarrColors.line(context),
                          ),
                        _requestTile(context, pending[i], isOnline),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _requestTile(
    BuildContext context,
    Map<String, dynamic> ride,
    bool isOnline,
  ) {
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);
    final fare = ((ride['estimated_fare'] ?? 0) as num).toDouble();
    final customer = (ride['customer_name'] ?? 'Customer').toString();
    final customerAvatar = ride['customer_avatar']?.toString();
    final pickupDistance = ride['pickup_distance_km'];
    final tripDistance = (ride['distance_km'] as num?)?.toDouble();
    final id = ride['id']?.toString() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CarrColors.primary.withValues(alpha: 0.18),
              ),
              clipBehavior: Clip.antiAlias,
              child: customerAvatar == null
                  ? Center(
                      child: Text(
                        customer.isNotEmpty ? customer[0].toUpperCase() : '?',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    )
                  : Image.network(
                      customerAvatar,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Center(
                        child: Text(
                          customer.isNotEmpty ? customer[0].toUpperCase() : '?',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                customer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: CarrColors.ink(context),
                ),
              ),
            ),
            Text(
              '₹${fare.toStringAsFixed(0)}',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
                color: CarrColors.ink(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _placeRow(
          context,
          icon: Icons.trip_origin_rounded,
          color: CarrColors.primary,
          label: 'Pickup',
          title: (ride['pickup_title'] ?? '').toString(),
          address: (ride['pickup_location'] ?? '').toString(),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Container(width: 2, height: 14, color: line),
        ),
        _placeRow(
          context,
          icon: Icons.location_on_rounded,
          color: CarrColors.danger,
          label: 'Drop',
          title: (ride['drop_title'] ?? '').toString(),
          address: (ride['drop_location'] ?? '').toString(),
        ),
        if (pickupDistance is num ||
            (tripDistance != null && tripDistance > 0)) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (pickupDistance is num)
                _distancePill(
                  context,
                  Icons.near_me_rounded,
                  '${pickupDistance.toDouble().toStringAsFixed(1)} km to pickup',
                ),
              if (tripDistance != null && tripDistance > 0)
                _distancePill(
                  context,
                  Icons.route_rounded,
                  '${tripDistance.toStringAsFixed(1)} km trip',
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: isOnline ? () => _accept(ride) : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: CarrColors.primary,
              foregroundColor: Colors.black,
              disabledBackgroundColor:
                  CarrColors.primary.withValues(alpha: 0.4),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Accept Ride',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () {
              setState(() => _rejected.add(id));
              RideAlertService.instance.suppress(id);
              _bloc.add(DeclineRide(ride));
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: muted,
              side: BorderSide(color: line),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Reject',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  Widget _placeRow(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String title,
    required String address,
  }) {
    final headline = title.isNotEmpty ? title : address;
    final sub = title.isNotEmpty && title != address ? address : null;
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: CarrColors.muted(context),
                ),
              ),
              Text(
                headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: CarrColors.ink(context),
                ),
              ),
              if (sub != null)
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 11, color: CarrColors.muted(context)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _emptyRequests(BuildContext context) {
    final muted = CarrColors.muted(context);
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Column(
          children: [
            Icon(Icons.notifications_active_outlined, color: muted, size: 28),
            const SizedBox(height: 10),
            Text(
              'No ride requests right now',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: CarrColors.ink(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Stay online and pull down to refresh.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _activeRidesCard(
    BuildContext context,
    List<Map<String, dynamic>> rides,
    Map<String, dynamic>? driver,
  ) {
    final line = CarrColors.line(context);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: CarrColors.line(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: CarrColors.isDark(context) ? 0.3 : 0.07,
            ),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Builder(builder: (context) {
            final first = rides.isEmpty ? null : rides.first;
            final status =
                first == null ? '' : (first['status'] ?? '').toString();
            final inTrip = status == 'picked_up' || status == 'in_progress';
            final statusLabel = inTrip ? 'IN TRIP' : 'EN ROUTE';
            final estimatedFare =
                ((first?['estimated_fare'] ?? 0) as num).toDouble();
            final finalFare = ((first?['final_fare'] ?? 0) as num).toDouble();
            final fare = finalFare > 0 ? finalFare : estimatedFare;
            return Row(
              children: [
                Text(
                  'Active rides',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: CarrColors.muted(context),
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: CarrColors.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    statusLabel,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                      color: CarrColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '₹${fare.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: CarrColors.ink(context),
                  ),
                ),
              ],
            );
          }),
          const SizedBox(height: 10),
          for (var i = 0; i < rides.length; i++) ...[
            if (i > 0) Divider(height: 20, color: line),
            _activeRideTile(context, rides[i], driver),
          ],
        ],
      ),
    );
  }

  Widget _activeRideTile(
    BuildContext context,
    Map<String, dynamic> ride,
    Map<String, dynamic>? driver,
  ) {
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);
    final pinVerified = ride['pin_verified'] == true;
    final awaitingPayment = ride['awaiting_payment'] == true;
    final status = (ride['status'] ?? '').toString();
    final inTrip = status == 'picked_up' || status == 'in_progress';
    final pickupDistance = _driverToPickupKm(ride, driver);
    final tripDistance = _tripDistanceKm(ride);
    final nearPickup = pickupDistance != null &&
        pickupDistance * 1000 <= kPickupStartRadiusMeters;
    final customer = (ride['customer_name'] ?? 'Customer').toString();
    final customerAvatar = ride['customer_avatar']?.toString();

    final toPickup = !pinVerified && status == 'accepted';
    final navLat = toPickup ? ride['pickup_lat'] : ride['drop_lat'];
    final navLng = toPickup ? ride['pickup_lng'] : ride['drop_lng'];
    final navLabel = toPickup ? 'pickup' : 'drop';
    final hasNav = navLat is num && navLng is num;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CarrColors.primary.withValues(alpha: 0.18),
              ),
              clipBehavior: Clip.antiAlias,
              child: customerAvatar == null
                  ? Center(
                      child: Text(
                        customer.isNotEmpty ? customer[0].toUpperCase() : '?',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    )
                  : Image.network(
                      customerAvatar,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Center(
                        child: Text(
                          customer.isNotEmpty ? customer[0].toUpperCase() : '?',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                customer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _placeRow(
          context,
          icon: Icons.trip_origin_rounded,
          color: CarrColors.primary,
          label: 'Pickup',
          title: (ride['pickup_title'] ?? '').toString(),
          address: (ride['pickup_location'] ?? '').toString(),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Container(width: 2, height: 14, color: line),
        ),
        _placeRow(
          context,
          icon: Icons.location_on_rounded,
          color: CarrColors.danger,
          label: 'Drop',
          title: (ride['drop_title'] ?? '').toString(),
          address: (ride['drop_location'] ?? '').toString(),
        ),
        if (inTrip) ...[
          const SizedBox(height: 12),
          _RideLiveCamera(
            key: ValueKey('live-camera-${ride['id']}'),
            rideId: (ride['id'] ?? '').toString(),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!pinVerified && status == 'accepted')
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: CarrColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 12,
                      color: CarrColors.primary,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Ask customer for the PIN',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: CarrColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            if (inTrip)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: CarrColors.success.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: CarrColors.success.withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 12,
                      color: CarrColors.success,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Picked up',
                      style: TextStyle(
                        fontSize: 12,
                        color: CarrColors.success,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            if (!inTrip && pickupDistance != null)
              _distancePill(
                context,
                Icons.near_me_rounded,
                '${pickupDistance.toStringAsFixed(1)} km to pickup',
              ),
            if (tripDistance != null)
              _distancePill(
                context,
                Icons.route_rounded,
                '${tripDistance.toStringAsFixed(1)} km trip',
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (!pinVerified && status == 'accepted' && !nearPickup)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              pickupDistance == null
                  ? 'Turn on driver location to start the ride.'
                  : 'Move within ${kPickupStartRadiusMeters.toStringAsFixed(0)} m of the pickup to start the ride (${pickupDistance.toStringAsFixed(1)} km away).',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ),
        Row(
          children: [
            if (!pinVerified && status == 'accepted')
              Expanded(
                child: ElevatedButton(
                  onPressed: nearPickup ? () => _verifyPin(ride) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CarrColors.primary,
                    foregroundColor: Colors.black,
                    disabledBackgroundColor:
                        CarrColors.primary.withValues(alpha: 0.35),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Start Ride',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            if ((pinVerified ||
                    status == 'picked_up' ||
                    status == 'in_progress') &&
                status != 'completed' &&
                !awaitingPayment)
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _complete(ride),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CarrColors.success,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Complete Ride',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            if (awaitingPayment)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    color: CarrColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.hourglass_top_rounded,
                        size: 16,
                        color: CarrColors.warning,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Awaiting payment',
                        style: TextStyle(
                          color: CarrColors.warning,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (hasNav) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _navigate(
                    navLat.toDouble(),
                    navLng.toDouble(),
                    navLabel,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: CarrColors.primary,
                    side: BorderSide(
                      color: CarrColors.primary.withValues(alpha: 0.6),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.directions_rounded, size: 18),
                  label: const Text(
                    'Navigate',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _distancePill(BuildContext context, IconData icon, String label) {
    final muted = CarrColors.muted(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CarrColors.line(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: muted),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ],
      ),
    );
  }

  double? _driverToPickupKm(
    Map<String, dynamic> ride,
    Map<String, dynamic>? driver,
  ) {
    final pickupLat = ride['pickup_lat'];
    final pickupLng = ride['pickup_lng'];
    final driverLat = driver?['last_lat'];
    final driverLng = driver?['last_lng'];
    if (pickupLat is! num ||
        pickupLng is! num ||
        driverLat is! num ||
        driverLng is! num) {
      return null;
    }
    return Geolocator.distanceBetween(
          driverLat.toDouble(),
          driverLng.toDouble(),
          pickupLat.toDouble(),
          pickupLng.toDouble(),
        ) /
        1000;
  }

  double? _tripDistanceKm(Map<String, dynamic> ride) {
    final stored = ride['distance_km'];
    if (stored is num && stored > 0) return stored.toDouble();
    final pickupLat = ride['pickup_lat'];
    final pickupLng = ride['pickup_lng'];
    final dropLat = ride['drop_lat'];
    final dropLng = ride['drop_lng'];
    if (pickupLat is! num ||
        pickupLng is! num ||
        dropLat is! num ||
        dropLng is! num) {
      return null;
    }
    return Geolocator.distanceBetween(
          pickupLat.toDouble(),
          pickupLng.toDouble(),
          dropLat.toDouble(),
          dropLng.toDouble(),
        ) /
        1000;
  }

  Widget _weekCard(
    BuildContext context, {
    required double earned,
    required int trips,
    required double? rating,
  }) {
    final muted = CarrColors.muted(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CarrColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: CarrColors.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: CarrColors.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.trending_up_rounded,
              color: Colors.black,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This week',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
                Text(
                  '₹${earned.toStringAsFixed(0)} earned',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: CarrColors.ink(context),
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$trips ride${trips == 1 ? '' : 's'}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: CarrColors.ink(context),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.star_rounded,
                    size: 14,
                    color: CarrColors.primary,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    rating == null ? '—' : rating.toStringAsFixed(1),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _todayRides(
    BuildContext context,
    List<Map<String, dynamic>> rides,
  ) {
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);
    final recent = rides.take(3).toList();

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: CarrColors.isDark(context) ? 0.3 : 0.07,
            ),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                "Today's rides",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: CarrColors.muted(context),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => context.go('/rides?today=1'),
                style: TextButton.styleFrom(
                  foregroundColor: CarrColors.primary,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View all',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: 3),
                    Icon(Icons.chevron_right_rounded, size: 16),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (recent.isEmpty)
            Row(
              children: [
                Icon(Icons.route_outlined, size: 18, color: muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No completed rides yet today.',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                for (var i = 0; i < recent.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _TodaysRidesTile(ride: recent[i]),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _TodaysRidesTile extends StatelessWidget {
  final Map<String, dynamic> ride;
  const _TodaysRidesTile({required this.ride});

  Color _statusColor(BuildContext context, String status) {
    switch (status) {
      case 'completed':
        return CarrColors.success;
      case 'cancelled':
        return CarrColors.danger;
      case 'pending':
        return CarrColors.warning;
      default:
        return CarrColors.brand(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = CarrColors.muted(context);
    final ink = CarrColors.ink(context);
    final line = CarrColors.line(context);
    final fare = ((ride['final_fare'] ?? 0) as num).toDouble() > 0
        ? ((ride['final_fare']) as num).toDouble()
        : ((ride['estimated_fare'] ?? 0) as num).toDouble();
    final pickupTitle =
        (ride['pickup_title'] ?? ride['pickup_location'] ?? '').toString();
    final dropTitle =
        (ride['drop_title'] ?? ride['drop_location'] ?? '').toString();
    final pickup = (ride['pickup_location'] ?? '').toString();
    final drop = (ride['drop_location'] ?? '').toString();
    final status = (ride['status'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _leg(context, Icons.trip_origin_rounded, CarrColors.primary,
                    'Pickup', pickupTitle, pickup, muted),
                Padding(
                  padding: const EdgeInsets.only(left: 7),
                  child: Container(width: 2, height: 10, color: line),
                ),
                _leg(context, Icons.location_on_rounded, CarrColors.danger,
                    'Drop', dropTitle, drop, muted),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${fare.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: ink,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor(context, status).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  status.replaceAll('_', ' ').toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                    color: _statusColor(context, status),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _leg(BuildContext context, IconData icon, Color color, String label,
      String title, String address, Color muted) {
    return Row(
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != address)
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: CarrColors.ink(context),
                  ),
                ),
              Text(
                address,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RideLiveCamera extends StatefulWidget {
  final String rideId;

  const _RideLiveCamera({super.key, required this.rideId});

  @override
  State<_RideLiveCamera> createState() => _RideLiveCameraState();
}

class _RideLiveCameraState extends State<_RideLiveCamera>
    with WidgetsBindingObserver {
  final LiveStreamService _service = LiveStreamService.instance;
  bool _starting = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    if (!mounted) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      await _service.start(widget.rideId);
      if (!mounted) return;
      setState(() => _starting = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _service.setCameraPaused(true);
    } else if (state == AppLifecycleState.resumed) {
      _service.setCameraPaused(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: CarrColors.danger.withValues(alpha: 0.6),
          width: 1.2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          children: [
            Positioned.fill(child: _preview()),
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CarrColors.danger,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: Colors.white),
                    SizedBox(width: 5),
                    Text(
                      'LIVE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!_starting && _error == null)
              Positioned(
                top: 6,
                right: 6,
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _service.flipCamera,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.cameraswitch_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 8,
              child: Text(
                'Visible to customer, admin and shared link',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.75),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview() {
    if (_starting) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white70,
          ),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.videocam_off_rounded,
                color: Colors.white54,
                size: 26,
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _start,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white24,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                ),
                child: const Text('Retry', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
      );
    }
    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final track = _service.cameraTrack;
        if (track == null) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white70,
              ),
            ),
          );
        }
        return VideoTrackRenderer(
          track,
          fit: VideoViewFit.cover,
          mirrorMode: VideoViewMirrorMode.auto,
        );
      },
    );
  }
}
