import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../services/api_service.dart';
import '../../../domain/usecases/ride_usecases.dart';

part 'tracking_event.dart';
part 'tracking_state.dart';

class TrackingBloc extends Bloc<TrackingEvent, TrackingState> {
  final RideTracking rideTracking;
  final LoadRideRoute loadRideRoute;
  final CancelRide cancelRide;
  final RateRide rateRide;
  final SendRideSos sendRideSos;
  final CreateRideShareLink createRideShareLink;
  final PayRide payRide;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _poll;
  Timer? _routeTimer;
  Timer? _ping;
  String? _rideId;
  bool _routeLoading = false;

  TrackingBloc(
      {required this.rideTracking,
      required this.loadRideRoute,
      required this.cancelRide,
      required this.rateRide,
      required this.sendRideSos,
      required this.createRideShareLink,
      required this.payRide})
      : super(const TrackingInitial()) {
    on<LoadTracking>((event, emit) async {
      _rideId = event.rideId;
      emit(const TrackingLoading());
      try {
        final data = await rideTracking(event.rideId);
        if (data == null) {
          emit(const TrackingFailure('Could not load tracking'));
        } else {
          emit(TrackingLoaded(data));
          final status = data['status']?.toString();
          if (status == 'completed' || status == 'cancelled') {
            _refreshRoute(event.rideId);
          } else {
            _startLive(event.rideId);
          }
        }
      } catch (e) {
        emit(const TrackingFailure('Tracking error'));
      }
    });

    on<TrackingUpdated>((event, emit) {
      final current = state;
      final Map<String, dynamic> updated;
      if (current is TrackingLoaded) {
        updated = <String, dynamic>{...current.data, ...event.data};
      } else {
        updated = event.data;
      }
      emit(TrackingLoaded(updated));
      final status = updated['status']?.toString();
      if (status == 'completed' || status == 'cancelled') {
        _stopLive();
        _refreshRoute(updated['ride_id']?.toString() ?? _rideId ?? '');
      }
    });

    on<TrackingRouteUpdated>((event, emit) {
      final current = state;
      if (current is! TrackingLoaded) return;
      emit(TrackingLoaded({
        ...current.data,
        'route_points': event.data['points'] ?? const [],
        'travelled_points': event.data['travelled'] ?? const [],
        'approach_points': event.data['approach'] ?? const [],
        'route_provider': event.data['provider'],
      }));
    });

    on<CancelTracking>((event, emit) async {
      final result = await cancelRide(event.rideId);
      final error = result['error'] as String?;
      if (error != null) {
        final current = state is TrackingLoaded
            ? (state as TrackingLoaded).copyWith(actionError: error)
            : TrackingLoaded({'status': 'cancelled'}, actionError: error);
        emit(current);
        return;
      }
      final current = state;
      final Map<String, dynamic> updated;
      if (current is TrackingLoaded) {
        updated = <String, dynamic>{
          ...current.data,
          ...result,
          'status': 'cancelled',
          'cancellation_fee': result['cancellation_fee']
        };
      } else {
        updated = <String, dynamic>{...result, 'status': 'cancelled'};
      }
      emit(TrackingLoaded(updated,
          notice:
              'Ride cancelled. ${result['cancellation_fee'] > 0 ? 'Fee: ₹${result['cancellation_fee']}' : ''}'));
      _stopLive();
    });

    on<PayRideEvent>((event, emit) async {
      final current = state;
      if (current is! TrackingLoaded) {
        emit(const TrackingLoaded({'status': 'pending'},
            actionError: 'No ride loaded'));
        return;
      }
      final result = await payRide(event.rideId);
      final error = result['error'] as String?;
      if (error != null) {
        emit(current.copyWith(actionError: error));
        return;
      }
      final updated = <String, dynamic>{
        ...current.data,
        ...result,
        'status': 'completed',
        'is_paid': true,
        'awaiting_payment': false,
      };
      emit(TrackingLoaded(updated, notice: 'Payment successful'));
      _stopLive();
      _refreshRoute(event.rideId);
    });

    on<SubmitRating>((event, emit) async {
      final current = state;
      if (current is! TrackingLoaded) {
        emit(const TrackingLoaded({'status': 'pending'},
            actionError: 'No ride loaded'));
        return;
      }
      final result = await rateRide(current.data['ride_id']?.toString() ?? '',
          event.rating, event.comment);
      if (result['error'] != null) {
        emit(current.copyWith(actionError: result['error'] as String?));
        return;
      }
      final updated = <String, dynamic>{
        ...current.data,
        'driver_rating_given': result['rating'],
        'driver_review': event.comment
      };
      emit(TrackingLoaded(updated, notice: 'Thanks for rating'));
    });

    on<SendSosEvent>((event, emit) async {
      final current = state;
      if (current is! TrackingLoaded) {
        emit(const TrackingLoaded({'status': 'pending'},
            actionError: 'No ride loaded'));
        return;
      }
      final rideId = event.rideId;
      final result = await sendRideSos(
        rideId,
        description: event.description,
        lat: event.lat ?? current.data['pickup_lat'],
        lng: event.lng ?? current.data['pickup_lng'],
      );
      if (result['error'] != null) {
        emit(current.copyWith(actionError: result['error'] as String?));
        return;
      }
      emit(current.copyWith(notice: 'SOS sent. Help is on the way.'));
    });

    on<CreateShareLinkEvent>((event, emit) async {
      final current = state;
      if (current is! TrackingLoaded) {
        emit(const TrackingLoaded({'status': 'pending'},
            actionError: 'No ride loaded'));
        return;
      }
      final result = await createRideShareLink(event.rideId);
      if (result['error'] != null) {
        emit(current.copyWith(actionError: result['error'] as String?));
        return;
      }
      emit(current.copyWith(
          shareUrl: result['share_url']?.toString(),
          shareRequestId: current.shareRequestId + 1,
          notice: 'Share link ready'));
    });
  }

  void _startLive(String rideId) {
    final token = ApiService.token;
    if (token == null) return;
    // Stop previous
    _stopLive();
    try {
      final channel = WebSocketChannel.connect(
        Uri.parse(ApiService.wsUrl('/ws/rides/$rideId?token=$token')),
      );
      _channel = channel;
      _socketSub = channel.stream.listen(
        (event) {
          try {
            final message = jsonDecode(event as String);
            if (message is Map &&
                message['event'] == 'ride_update' &&
                message['data'] is Map) {
              final data = (message['data'] as Map).cast<String, dynamic>();
              if (!isClosed) add(TrackingUpdated(data));
            }
          } catch (_) {}
        },
        onError: (_) => _reconnect(rideId),
        onDone: () => _reconnect(rideId),
      );
      _poll = Timer.periodic(
          const Duration(seconds: 5), (_) => _pollTracking(rideId));
      _routeTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _refreshRoute(rideId),
      );
      _refreshRoute(rideId);
      _ping = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          channel.sink.add('ping');
        } catch (_) {}
      });
    } catch (_) {}
  }

  Future<void> _pollTracking(String rideId) async {
    final data = await rideTracking(rideId);
    if (data != null && !isClosed) {
      add(TrackingUpdated(data));
    }
  }

  Future<void> _refreshRoute(String rideId) async {
    if (rideId.isEmpty || _routeLoading || isClosed) return;
    _routeLoading = true;
    try {
      final data = await loadRideRoute(rideId);
      if (data != null && !isClosed) {
        add(TrackingRouteUpdated(data));
      }
    } finally {
      _routeLoading = false;
    }
  }

  void _reconnect(String rideId) {
    if (isClosed) return;
    if (_rideId != rideId) return;
    final status = (state is TrackingLoaded
        ? (state as TrackingLoaded).data['status']?.toString()
        : null);
    if (status == 'completed' || status == 'cancelled') return;
    Future.delayed(const Duration(seconds: 3), () {
      if (!isClosed && _rideId == rideId) {
        _startLive(rideId);
      }
    });
  }

  void _stopLive() {
    _poll?.cancel();
    _poll = null;
    _routeTimer?.cancel();
    _routeTimer = null;
    _ping?.cancel();
    _ping = null;
    _socketSub?.cancel();
    _socketSub = null;
    _channel?.sink.close();
    _channel = null;
  }

  @override
  Future<void> close() {
    _stopLive();
    return super.close();
  }
}
