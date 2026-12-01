import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../presentation/blocs/driver/driver_bloc.dart';
import '../services/ride_alert_service.dart';
import 'incoming_ride_overlay.dart';

/// Watches the driver's live offers for the whole shell (Home, Rides, Earnings,
/// Rates, Profile) and keeps the ringtone, notification and full-screen prompt
/// in sync with them.
///
/// While the driver is online the app keeps a background location session
/// alive, so this widget still receives socket events when the app is
/// minimised. In that case only the sound + notification fire; the in-app
/// prompt is shown as soon as the driver returns to the app.
class RideAlertWatcher extends StatefulWidget {
  final Widget child;

  const RideAlertWatcher({super.key, required this.child});

  @override
  State<RideAlertWatcher> createState() => _RideAlertWatcherState();
}

class _RideAlertWatcherState extends State<RideAlertWatcher> {
  Timer? _ticker;
  StreamSubscription<DriverState>? _sub;
  final Set<String> _alerted = <String>{};
  final Set<String> _handled = <String>{};
  bool _overlayVisible = false;

  @override
  void initState() {
    super.initState();
    RideAlertService.instance.init();
    final bloc = context.read<DriverBloc>();
    _sub = bloc.stream.listen(_onState);
    _onState(bloc.state);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final state = bloc.state;
      if (state is DriverReady) _sync(state.pendingRides);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _sub?.cancel();
    RideAlertService.instance.stop();
    super.dispose();
  }

  void _onState(DriverState state) {
    if (state is DriverReady) _sync(state.pendingRides);
  }

  void _sync(List<dynamic> pendingRides) {
    if (!mounted) return;
    final bloc = context.read<DriverBloc>();
    final activeIds = <String>{};
    final state = bloc.state;
    if (state is DriverReady) {
      for (final ride in state.activeRides) {
        final id = ride['id']?.toString();
        if (id != null) activeIds.add(id);
      }
    }

    final live = pendingRides
        .whereType<Map>()
        .map((r) => r.cast<String, dynamic>())
        .where((r) {
          final id = r['id']?.toString() ?? '';
          return id.isNotEmpty &&
              !_handled.contains(id) &&
              !activeIds.contains(id) &&
              _secondsLeft(r) > 0;
        })
        .toList();

    if (live.isEmpty) {
      if (RideAlertService.instance.isAlerting) RideAlertService.instance.stop();
      _alerted.clear();
      return;
    }

    final ride = live.first;
    final rideId = ride['id']!.toString();

    if (!_alerted.contains(rideId)) {
      _alerted.add(rideId);
      final fare = ((ride['estimated_fare'] ?? 0) as num).toDouble();
      final customer = (ride['customer_name'] ?? 'Customer').toString();
      final pickup =
          (ride['pickup_title'] ?? ride['pickup_location'] ?? '').toString();
      RideAlertService.instance.start(
        rideId: rideId,
        title: 'New ride request from $customer',
        body: pickup.isEmpty
            ? '₹${fare.toStringAsFixed(0)} · Tap to view'
            : '₹${fare.toStringAsFixed(0)} · $pickup',
        customerName: customer,
        fareLabel: '₹${fare.toStringAsFixed(0)}',
        pickup: pickup,
        expiresAt: _expiresAt(ride),
      );
    }

    _maybeShowPrompt(ride);
  }

  void _maybeShowPrompt(Map<String, dynamic> ride) {
    if (_overlayVisible || !mounted) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    final id = ride['id']?.toString() ?? '';
    if (id.isEmpty || _handled.contains(id)) return;
    if (RideAlertService.instance.activeRideId != id) return;

    _overlayVisible = true;
    final bloc = context.read<DriverBloc>();
    IncomingRideOverlay.show(
      context,
      ride: ride,
      onAccept: () {
        _overlayVisible = false;
        _handled.add(id);
        RideAlertService.instance.stop();
        bloc.add(AcceptRide(ride));
      },
      onDecline: () {
        _overlayVisible = false;
        _handled.add(id);
        RideAlertService.instance.stop();
        bloc.add(DeclineRide(ride));
      },
    ).whenComplete(() => _overlayVisible = false);
  }

  int _secondsLeft(Map<String, dynamic> ride) {
    final raw = ride['dispatch_expires_at']?.toString();
    final fallback = ((ride['seconds_left'] as num?) ?? 0).toInt();
    if (raw == null || raw.isEmpty) return fallback;
    final hasZone = raw.endsWith('Z') || raw.contains('+');
    final expires = DateTime.tryParse(hasZone ? raw : '${raw}Z')?.toLocal();
    if (expires == null) return fallback;
    final seconds = expires.difference(DateTime.now()).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  DateTime? _expiresAt(Map<String, dynamic> ride) {
    final raw = ride['dispatch_expires_at']?.toString();
    if (raw != null && raw.isNotEmpty) {
      final hasZone = raw.endsWith('Z') || raw.contains('+');
      final parsed = DateTime.tryParse(hasZone ? raw : '${raw}Z');
      if (parsed != null) return parsed;
    }
    final seconds = _secondsLeft(ride);
    if (seconds <= 0) return null;
    return DateTime.now().add(Duration(seconds: seconds));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
