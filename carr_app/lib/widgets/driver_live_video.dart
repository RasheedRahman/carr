import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import '../core/theme.dart';
import '../services/api_service.dart';

/// Subscribes to the driver's live camera for a ride. Only valid while the
/// backend reports the stream as live; the ride screen mounts it on demand.
class DriverLiveVideo extends StatefulWidget {
  final String rideId;
  final String? shareToken;

  const DriverLiveVideo({super.key, required this.rideId, this.shareToken});

  @override
  State<DriverLiveVideo> createState() => _DriverLiveVideoState();
}

class _DriverLiveVideoState extends State<DriverLiveVideo> {
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  RemoteVideoTrack? _track;
  String? _error;
  bool _connecting = true;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    final info = await ApiService.rideStream(widget.rideId);
    final error = info['error'];
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _connecting = false;
        _error = error.toString();
      });
      return;
    }
    final room = Room(
      roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true),
    );
    _listener = room.createListener()
      ..on<TrackSubscribedEvent>((event) {
        final track = event.track;
        if (track is RemoteVideoTrack && mounted) {
          setState(() {
            _track = track;
            _connecting = false;
          });
        }
      })
      ..on<RoomDisconnectedEvent>((_) {
        if (mounted) {
          setState(() {
            _track = null;
            _connecting = false;
            _error ??= 'Driver camera went offline';
          });
        }
      });
    try {
      await room.connect(
        _clientUrl(info['url']?.toString() ?? ''),
        info['token']?.toString() ?? '',
      );
      if (!mounted) {
        await room.disconnect();
        return;
      }
      _room = room;
      for (final participant in room.remoteParticipants.values) {
        for (final publication in participant.videoTrackPublications) {
          final track = publication.track;
          if (track is RemoteVideoTrack) {
            setState(() {
              _track = track;
              _connecting = false;
            });
          }
        }
      }
      if (mounted && _track == null) {
        setState(() => _connecting = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _error = 'Could not connect to the driver camera';
      });
    }
  }

  @override
  void dispose() {
    _listener?.dispose();
    final room = _room;
    _room = null;
    room?.disconnect();
    super.dispose();
  }

  String _clientUrl(String url) {
    if (kIsWeb) return url;
    // The backend hands out ws://localhost:7880, which only makes sense on the
    // host machine. Point it at whatever host this app already reaches the API
    // on, so emulators (10.0.2.2) and real devices (LAN IP) both work.
    final apiHost = Uri.tryParse(ApiService.baseUrl)?.host;
    if (apiHost == null || apiHost.isEmpty) return url;
    if (!url.contains('localhost') && !url.contains('127.0.0.1')) return url;
    return url
        .replaceFirst('://localhost', '://$apiHost')
        .replaceFirst('://127.0.0.1', '://$apiHost');
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.videocam_off_rounded,
                color: Colors.white.withValues(alpha: 0.6), size: 30),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      );
    }
    final track = _track;
    if (_connecting || track == null) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white70,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Connecting to driver camera…',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      );
    }
    return VideoTrackRenderer(
      track,
      fit: VideoViewFit.cover,
    );
  }
}

/// Full-screen viewer dialog used from the tracking screen.
Future<void> showDriverLiveVideo(
  BuildContext context, {
  required String rideId,
}) {
  return showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: CarrColors.danger,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 7, color: Colors.white),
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
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Driver camera',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(c),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: DriverLiveVideo(rideId: rideId),
          ),
        ],
      ),
    ),
  );
}
