import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Telemetry captured when the detector believes the vehicle crashed.
class CrashEvent {
  final double impactG;
  final double speedBeforeKmh;
  final double speedAfterKmh;
  final double? lat;
  final double? lng;

  const CrashEvent({
    required this.impactG,
    required this.speedBeforeKmh,
    required this.speedAfterKmh,
    this.lat,
    this.lng,
  });
}

/// Watches the phone's accelerometer and GPS speed for a crash signature.
///
/// A single hard bump is not a crash: potholes, speed breakers and dropped
/// phones all spike the accelerometer. So an impact only counts when the
/// vehicle was actually moving before it and comes to a stop right after.
/// The UI must still ask the rider to confirm — this class only raises the
/// suspicion.
class CrashDetector {
  CrashDetector({
    required this.onCrashSuspected,
    this.impactThresholdG = 3.2,
    this.stationaryImpactThresholdG = 5.0,
    this.minSpeedBeforeKmh = 15,
    this.stoppedSpeedKmh = 6,
    this.stopWindow = const Duration(seconds: 7),
    this.movingMemory = const Duration(seconds: 10),
  });

  /// Called at most once per [start]/[stop] cycle.
  final void Function(CrashEvent event) onCrashSuspected;

  final double impactThresholdG;

  /// A stationary car has no "speed drop" to prove a crash, so the impact
  /// alone has to be more severe to skip door slams and dropped phones.
  final double stationaryImpactThresholdG;
  final double minSpeedBeforeKmh;
  final double stoppedSpeedKmh;
  final Duration stopWindow;
  final Duration movingMemory;

  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<Position>? _positionSub;
  Timer? _windowTimer;

  final List<_SpeedSample> _speeds = [];
  Position? _lastPosition;
  bool _armed = false;
  bool _fired = false;
  double _pendingImpactG = 0;
  DateTime? _impactAt;

  bool get isRunning => _armed;

  Future<void> start() async {
    if (_armed) return;
    _armed = true;
    _fired = false;

    _accelSub = accelerometerEventStream(
      samplingPeriod: SensorInterval.normalInterval,
    ).listen(_onAccelerometer, onError: (_) {});

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      // distanceFilter must stay 0: updates stop once the vehicle stops, so a
      // non-zero filter would hide the "speed dropped to zero" half of the
      // crash signature.
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      ).listen(_onPosition, onError: (_) {});
    } catch (_) {}
  }

  void stop() {
    _armed = false;
    _windowTimer?.cancel();
    _windowTimer = null;
    _accelSub?.cancel();
    _accelSub = null;
    _positionSub?.cancel();
    _positionSub = null;
    _speeds.clear();
    _impactAt = null;
    _pendingImpactG = 0;
  }

  void _onPosition(Position position) {
    _lastPosition = position;
    final kmh = math.max(0.0, position.speed * 3.6);
    final now = DateTime.now();
    _speeds.add(_SpeedSample(now, kmh));
    _speeds.removeWhere(
      (s) => now.difference(s.at) > movingMemory,
    );
    if (_impactAt != null && kmh <= stoppedSpeedKmh) _confirm();
  }

  void _onAccelerometer(AccelerometerEvent event) {
    if (!_armed || _fired || _impactAt != null) return;
    final g = math.sqrt(
          event.x * event.x + event.y * event.y + event.z * event.z,
        ) /
        9.80665;
    final moving = _wasMoving();

    if (moving) {
      if (g < impactThresholdG) return;
      _pendingImpactG = g;
      _impactAt = DateTime.now();
      // If the vehicle keeps rolling, the "stop" never arrives and the window
      // simply expires — most likely a pothole or a dropped phone.
      _windowTimer = Timer(stopWindow, _expireWindow);
      return;
    }

    // Rear-ended while stopped at a signal, parked, etc. There is no speed
    // drop to wait for, so a hard enough impact is enough on its own.
    if (g < stationaryImpactThresholdG) return;
    if (!_isStationaryNow) return;
    _pendingImpactG = g;
    _fireStationary();
  }

  bool get _isStationaryNow {
    if (_speeds.isEmpty && _lastPosition == null) return true;
    final kmh =
        _speeds.isEmpty ? (_lastPosition?.speed ?? 0) * 3.6 : _speeds.last.kmh;
    return kmh <= stoppedSpeedKmh + 2;
  }

  void _fireStationary() {
    if (_fired) return;
    _fired = true;
    final impact = _pendingImpactG;
    final speed = math.max(0.0, (_lastPosition?.speed ?? 0) * 3.6);
    final pos = _lastPosition;
    stop();
    onCrashSuspected(CrashEvent(
      impactG: impact,
      speedBeforeKmh: speed,
      speedAfterKmh: speed,
      lat: pos?.latitude,
      lng: pos?.longitude,
    ));
  }

  bool _wasMoving() {
    final now = DateTime.now();
    _speeds.removeWhere((s) => now.difference(s.at) > movingMemory);
    if (_speeds.isEmpty) {
      final speed = _lastPosition?.speed ?? 0;
      return speed * 3.6 >= minSpeedBeforeKmh;
    }
    return _speeds.any((s) => s.kmh >= minSpeedBeforeKmh);
  }

  double get _speedBefore {
    if (_speeds.isEmpty) {
      return math.max(0.0, (_lastPosition?.speed ?? 0) * 3.6);
    }
    return _speeds.map((s) => s.kmh).reduce(math.max);
  }

  void _confirm() {
    if (_fired) return;
    _fired = true;
    final impact = _pendingImpactG;
    final before = _speedBefore;
    final after = math.max(0.0, (_lastPosition?.speed ?? 0) * 3.6);
    final pos = _lastPosition;
    _windowTimer?.cancel();
    _windowTimer = null;
    _impactAt = null;
    stop();
    onCrashSuspected(CrashEvent(
      impactG: impact,
      speedBeforeKmh: before,
      speedAfterKmh: after,
      lat: pos?.latitude,
      lng: pos?.longitude,
    ));
  }

  void _expireWindow() {
    _windowTimer = null;
    _impactAt = null;
    _pendingImpactG = 0;
  }
}

class _SpeedSample {
  final DateTime at;
  final double kmh;
  _SpeedSample(this.at, this.kmh);
}
