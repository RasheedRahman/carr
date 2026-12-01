import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_service.dart';

class DriverRealtimeService {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _ping;
  Timer? _reconnect;
  String? _driverId;
  String? _token;
  void Function(Map<String, dynamic> event)? _onEvent;
  bool _enabled = false;

  bool get isConnected => _channel != null;

  void connect(
    String driverId,
    String token,
    void Function(Map<String, dynamic> event) onEvent,
  ) {
    _enabled = true;
    _driverId = driverId;
    _token = token;
    _onEvent = onEvent;
    if (_channel != null) return;
    _open();
  }

  void disconnect() {
    _enabled = false;
    _reconnect?.cancel();
    _reconnect = null;
    _ping?.cancel();
    _ping = null;
    _subscription?.cancel();
    _subscription = null;
    _channel?.sink.close();
    _channel = null;
  }

  void _open() {
    final driverId = _driverId;
    final token = _token;
    if (!_enabled || driverId == null || token == null || token.isEmpty) return;
    try {
      final channel = WebSocketChannel.connect(
        Uri.parse(DriverApiService.wsUrl('/ws/drivers/$driverId?token=$token')),
      );
      _channel = channel;
      _subscription = channel.stream.listen(
        (message) {
          try {
            final decoded = jsonDecode(message as String);
            if (decoded is Map) {
              _onEvent?.call(decoded.cast<String, dynamic>());
            }
          } catch (_) {}
        },
        onError: (_) {
          _channel = null;
          _scheduleReconnect();
        },
        onDone: () {
          _channel = null;
          _scheduleReconnect();
        },
      );
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _channel?.sink.add('ping');
        } catch (_) {}
      });
    } catch (_) {
      _channel = null;
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (!_enabled) return;
    _ping?.cancel();
    _ping = null;
    _reconnect?.cancel();
    _reconnect = Timer(const Duration(seconds: 3), () {
      if (!_enabled || _channel != null) return;
      _open();
    });
  }
}
