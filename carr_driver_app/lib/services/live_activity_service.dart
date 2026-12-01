import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridges ride offers to an iOS Live Activity so the Lock Screen and Dynamic
/// Island show a system-rendered countdown while the app is minimised.
///
/// No-ops on Android, older iOS versions, and when the host app does not
/// provide the native `carr/live_activity` channel.
class LiveActivityService {
  LiveActivityService._();

  static final LiveActivityService instance = LiveActivityService._();

  static const MethodChannel _channel = MethodChannel('carr/live_activity');

  bool _unsupported = false;

  Future<void> start({
    required String rideId,
    required String customerName,
    required String fare,
    required String pickup,
    required DateTime expiresAt,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.iOS || _unsupported) return;
    try {
      await _channel.invokeMethod<bool>('start', <String, dynamic>{
        'rideId': rideId,
        'customerName': customerName,
        'fare': fare,
        'pickup': pickup,
        'expiresAtMs': expiresAt.millisecondsSinceEpoch,
      });
    } on MissingPluginException {
      _unsupported = true;
    } catch (e) {
      debugPrint('LiveActivityService start failed: $e');
    }
  }

  Future<void> end() async {
    if (defaultTargetPlatform != TargetPlatform.iOS || _unsupported) return;
    try {
      await _channel.invokeMethod<bool>('end');
    } on MissingPluginException {
      _unsupported = true;
    } catch (e) {
      debugPrint('LiveActivityService end failed: $e');
    }
  }
}
