import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import 'api_service.dart';

/// Publishes the driver's camera to the ride's LiveKit room. Viewers
/// (customer, admin dashboard, shared link) subscribe with token endpoints.
class LiveStreamService extends ChangeNotifier {
  LiveStreamService._();

  static final LiveStreamService instance = LiveStreamService._();

  Room? _room;
  String? _rideId;
  LocalVideoTrack? _cameraTrack;
  CameraPosition _position = CameraPosition.front;

  Room? get room => _room;
  String? get activeRideId => _rideId;
  LocalVideoTrack? get cameraTrack => _cameraTrack;
  bool get isPublishing => _room != null;

  Future<void> start(String rideId) async {
    if (_room != null && _rideId == rideId) {
      await _enableCamera();
      return;
    }
    await stop();
    final info = await DriverApiService.startLiveStream(rideId);
    final error = info['error'];
    if (error != null) throw Exception(error);
    final room = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: true,
        dynacast: true,
        defaultCameraCaptureOptions: CameraCaptureOptions(
          cameraPosition: CameraPosition.front,
        ),
      ),
    );
    try {
      await room.connect(
        _clientUrl(info['url']?.toString() ?? ''),
        info['token']?.toString() ?? '',
      );
      _room = room;
      _rideId = rideId;
      _position = CameraPosition.front;
      await _enableCamera();
    } catch (e) {
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await DriverApiService.stopLiveStream(rideId);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _enableCamera() async {
    final room = _room;
    if (room == null) return;
    final publication = await room.localParticipant?.setCameraEnabled(
      true,
      cameraCaptureOptions: CameraCaptureOptions(cameraPosition: _position),
    );
    final track = publication?.track;
    _cameraTrack = track is LocalVideoTrack ? track : null;
    notifyListeners();
    if (_cameraTrack == null) {
      throw Exception(
        'No camera available. Live video needs a physical device.',
      );
    }
  }

  Future<void> setCameraPaused(bool paused) async {
    final room = _room;
    if (room == null) return;
    try {
      final publication = await room.localParticipant?.setCameraEnabled(
        !paused,
        cameraCaptureOptions: CameraCaptureOptions(cameraPosition: _position),
      );
      final track = publication?.track;
      _cameraTrack = track is LocalVideoTrack ? track : null;
      notifyListeners();
    } catch (e) {
      debugPrint('LiveStreamService pause failed: $e');
    }
  }

  Future<void> flipCamera() async {
    if (_room == null) return;
    _position = _position == CameraPosition.front
        ? CameraPosition.back
        : CameraPosition.front;
    notifyListeners();
    try {
      await _room?.localParticipant?.setCameraEnabled(false);
      await _enableCamera();
    } catch (e) {
      debugPrint('LiveStreamService flip failed: $e');
    }
  }

  Future<void> stop() async {
    final room = _room;
    final rideId = _rideId;
    _room = null;
    _rideId = null;
    _cameraTrack = null;
    notifyListeners();
    if (rideId != null) {
      await DriverApiService.stopLiveStream(rideId);
    }
    try {
      await room?.disconnect();
    } catch (_) {}
  }

  String _clientUrl(String url) {
    if (kIsWeb) return url;
    // The backend hands out ws://localhost:7880, which only makes sense on the
    // host machine. Point it at whatever host this app already reaches the API
    // on, so emulators (10.0.2.2) and real devices (LAN IP) both work.
    final apiHost = Uri.tryParse(DriverApiService.baseUrl)?.host;
    if (apiHost == null || apiHost.isEmpty) return url;
    if (!url.contains('localhost') && !url.contains('127.0.0.1')) return url;
    return url
        .replaceFirst('://localhost', '://$apiHost')
        .replaceFirst('://127.0.0.1', '://$apiHost');
  }
}
