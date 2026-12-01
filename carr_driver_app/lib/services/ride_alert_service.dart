import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'live_activity_service.dart';

/// Plays the looping ride-request ringtone and raises a high-priority
/// notification so an incoming offer is visible even when the app is
/// minimised or the screen is locked.
class RideAlertService {
  RideAlertService._();

  static final RideAlertService instance = RideAlertService._();

  static const String _channelId = 'carr_ride_requests';
  static const String _channelName = 'Ride requests';
  static const String _soundAsset = 'sounds/ride_request.wav';
  static const String _soundResource = 'ride_request';
  static const String _soundFile = 'ride_request.wav';
  static const int _notificationId = 7101;

  final AudioPlayer _player = AudioPlayer();
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  String? _activeRideId;
  final Set<String> _suppressed = <String>{};

  String? get activeRideId => _activeRideId;
  bool get isAlerting => _activeRideId != null;

  /// Marks an offer as handled so it never rings or prompts again, even if the
  /// backend keeps re-sending it.
  void suppress(String rideId) {
    _suppressed.add(rideId);
    if (_activeRideId == rideId) stop();
  }

  bool isSuppressed(String rideId) => _suppressed.contains(rideId);

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.notificationRingtone,
            audioFocus: AndroidAudioFocus.gainTransient,
            stayAwake: true,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {AVAudioSessionOptions.duckOthers},
          ),
        ),
      );
    } catch (e) {
      debugPrint('RideAlertService audio setup failed: $e');
    }

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestSoundPermission: true,
        requestBadgePermission: false,
        defaultPresentAlert: true,
        defaultPresentSound: true,
      );
      await _plugin.initialize(
        const InitializationSettings(
          android: androidInit,
          iOS: darwinInit,
          macOS: darwinInit,
        ),
      );
    } catch (e) {
      debugPrint('RideAlertService notification init failed: $e');
    }

    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        await android.createNotificationChannel(
          AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: 'Incoming ride offers for Carr drivers',
            importance: Importance.max,
            playSound: true,
            sound: const RawResourceAndroidNotificationSound(_soundResource),
            enableVibration: true,
            vibrationPattern: Int64List.fromList(
              <int>[0, 800, 400, 800, 400, 1200],
            ),
            audioAttributesUsage: AudioAttributesUsage.alarm,
          ),
        );
        await android.requestNotificationsPermission();
      }
    } catch (e) {
      debugPrint('RideAlertService android channel failed: $e');
    }

    try {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      await ios?.requestPermissions(alert: true, sound: true, badge: false);
    } catch (e) {
      debugPrint('RideAlertService ios permission failed: $e');
    }
  }

  Future<void> start({
    required String rideId,
    String title = 'New ride request',
    String body = 'You have a new ride request nearby.',
    String? customerName,
    String? fareLabel,
    String? pickup,
    DateTime? expiresAt,
  }) async {
    if (_suppressed.contains(rideId)) return;
    if (_activeRideId == rideId) return;
    _activeRideId = rideId;
    await _playSound();
    await _notify(title: title, body: body);
    if (customerName != null && fareLabel != null && expiresAt != null) {
      await LiveActivityService.instance.start(
        rideId: rideId,
        customerName: customerName,
        fare: fareLabel,
        pickup: pickup == null || pickup.isEmpty ? body : pickup,
        expiresAt: expiresAt,
      );
    }
  }

  Future<void> stop() async {
    _activeRideId = null;
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _plugin.cancel(_notificationId);
    } catch (_) {}
    await LiveActivityService.instance.end();
  }

  Future<void> _playSound() async {
    try {
      await _player.stop();
      await _player.setVolume(1);
      await _player.play(AssetSource(_soundAsset));
    } catch (e) {
      debugPrint('RideAlertService play failed: $e');
    }
  }

  Future<void> _notify({required String title, required String body}) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Incoming ride offers for Carr drivers',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.call,
        fullScreenIntent: true,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(_soundResource),
        enableVibration: true,
        visibility: NotificationVisibility.public,
        ongoing: true,
        autoCancel: false,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      );
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
        sound: _soundFile,
        interruptionLevel: InterruptionLevel.active,
      );
      await _plugin.show(
        _notificationId,
        title,
        body,
        const NotificationDetails(
          android: androidDetails,
          iOS: darwinDetails,
          macOS: darwinDetails,
        ),
      );
    } catch (e) {
      debugPrint('RideAlertService notify failed: $e');
    }
  }
}
