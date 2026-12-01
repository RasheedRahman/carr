import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../domain/usecases/driver_usecases.dart';
import '../../../services/api_service.dart';
import '../../../services/driver_realtime_service.dart';

part 'driver_event.dart';
part 'driver_state.dart';

class DriverBloc extends Bloc<DriverEvent, DriverState> {
  final LoadDriver loadDriver;
  final PendingRides pendingRides;
  final ToggleAvailability toggleAvailability;
  final ShareLocation shareLocation;
  final AcceptRideUseCase acceptRideUseCase;
  final DeclineRideUseCase declineRideUseCase;
  final CompleteRideUseCase completeRideUseCase;
  final DriverRealtimeService realtime;
  bool _refreshingPending = false;

  DriverBloc({
    required this.loadDriver,
    required this.pendingRides,
    required this.toggleAvailability,
    required this.shareLocation,
    required this.acceptRideUseCase,
    required this.declineRideUseCase,
    required this.completeRideUseCase,
    DriverRealtimeService? realtime,
  })  : realtime = realtime ?? DriverRealtimeService(),
        super(const DriverInitial()) {
    on<RefreshDriver>((event, emit) async {
      final current = state is DriverReady ? state as DriverReady : null;
      emit(const DriverLoading());
      try {
        final drivers = await loadDriver();
        final rides = await pendingRides();
        final Map<String, dynamic>? driver =
            drivers.isNotEmpty && drivers.first is Map
                ? (drivers.first as Map).cast<String, dynamic>()
                : null;
        final online = driver?['is_available'] == true;
        emit(DriverReady(
          driver: driver,
          pendingRides: rides,
          activeRides: current?.activeRides ?? const [],
          isOnline: online,
        ));
        _syncSocket(online);
      } catch (_) {
        emit(const DriverFailure('Failed to load driver'));
      }
    });

    on<RefreshPendingRides>((event, emit) async {
      final current = state;
      if (current is! DriverReady || _refreshingPending) return;
      _refreshingPending = true;
      try {
        final rides = await pendingRides();
        final latest = state;
        if (latest is DriverReady) {
          emit(DriverReady(
            driver: latest.driver,
            pendingRides: rides,
            activeRides: latest.activeRides,
            isOnline: latest.isOnline,
            error: latest.error,
            notice: latest.notice,
          ));
        }
      } finally {
        _refreshingPending = false;
      }
    });

    on<ToggleOnline>((event, emit) async {
      final current = state;
      if (current is! DriverReady) return;
      final ok = await toggleAvailability(event.value);
      if (!ok) {
        emit(current.copyWith(error: 'Could not update availability.'));
        return;
      }
      emit(current.copyWith(
        isOnline: event.value,
        pendingRides: event.value ? current.pendingRides : const [],
      ));
      _syncSocket(event.value);
    });

    on<SharePosition>((event, emit) async {
      await shareLocation(event.lat, event.lng);
    });

    on<AcceptRide>((event, emit) async {
      final current = state;
      if (current is! DriverReady) return;
      final error = await acceptRideUseCase(event.ride['id'].toString());
      if (error != null) {
        emit(current.copyWith(error: error));
        return;
      }
      final pending = current.pendingRides
          .where((r) => r['id'] != event.ride['id'])
          .toList();
      emit(current.copyWith(
        pendingRides: pending,
        activeRides: [
          ...current.activeRides,
          {
            ...Map<String, dynamic>.from(event.ride),
            'status': 'accepted',
            'pin_verified': false,
          },
        ],
        notice: 'Ride accepted. Pick up the customer.',
      ));
    });

    on<DeclineRide>((event, emit) async {
      final current = state;
      if (current is! DriverReady) return;
      final rideId = event.ride['id'].toString();
      final error = await declineRideUseCase(rideId);
      if (error != null) {
        emit(current.copyWith(error: error));
        return;
      }
      emit(current.copyWith(
        pendingRides: current.pendingRides
            .where((r) => !(r is Map && r['id']?.toString() == rideId))
            .toList(),
        notice: 'Ride declined.',
      ));
    });

    on<RidePinVerified>((event, emit) {
      final current = state;
      if (current is! DriverReady) return;
      final rideId = event.ride['id']?.toString();
      if (rideId == null) return;
      final active = current.activeRides
          .map((r) => r['id']?.toString() == rideId
              ? {
                  ...r,
                  'pin_verified': true,
                  'status': 'picked_up',
                }
              : r)
          .toList();
      emit(current.copyWith(activeRides: active, notice: 'Ride started.'));
    });

    on<CompleteRide>((event, emit) async {
      final current = state;
      if (current is! DriverReady) return;
      final fare = (event.ride['estimated_fare'] ?? 0) as num;
      final result = await completeRideUseCase(
        event.ride['id'].toString(),
        fare.toDouble(),
      );
      final error = result['error'] as String?;
      if (error != null) {
        emit(current.copyWith(error: error));
        return;
      }
      if (result['awaiting_payment'] == true) {
        final rideId = event.ride['id']?.toString();
        final active = current.activeRides
            .map((r) => r['id']?.toString() == rideId
                ? {...r, 'awaiting_payment': true}
                : r)
            .toList();
        emit(current.copyWith(
          activeRides: active,
          notice: 'Payment request sent. Waiting for the customer to pay.',
        ));
        return;
      }
      final active = current.activeRides
          .where((r) => r['id'] != event.ride['id'])
          .toList();
      emit(current.copyWith(
        activeRides: active,
        notice: 'Ride completed. ₹${fare.toStringAsFixed(0)} earned.',
      ));
    });

    on<ClearDriverNotice>((event, emit) {
      final current = state;
      if (current is DriverReady) emit(current.copyWith());
    });

    on<ClearDriverError>((event, emit) {
      final current = state;
      if (current is DriverReady) emit(current.copyWith());
    });

    on<DriverRealtimeEvent>((event, emit) {
      final current = state;
      if (current is! DriverReady) return;
      final data = event.data;
      final kind = (data['event'] ?? '').toString();
      final payload = data['data'];
      final map = payload is Map
          ? payload.cast<String, dynamic>()
          : <String, dynamic>{};
      if (kind == 'snapshot') {
        final offers = _maps(map['offers']);
        final active = _maps(map['active_rides']);
        emit(current.copyWith(
          pendingRides: offers,
          activeRides: active,
        ));
        return;
      }
      if (kind == 'ride_offer') {
        final rideId = map['id']?.toString();
        if (rideId == null) return;
        final rides = [
          ...current.pendingRides
              .where((r) => (r is Map) && r['id']?.toString() != rideId),
          map,
        ];
        emit(current.copyWith(
          pendingRides: rides,
          notice: 'New ride request nearby.',
        ));
        return;
      }
      if (kind == 'ride_offer_expired' || kind == 'ride_taken') {
        final rideId = map['ride_id']?.toString();
        if (rideId == null) return;
        emit(current.copyWith(
          pendingRides: current.pendingRides
              .where((r) => !(r is Map && r['id']?.toString() == rideId))
              .toList(),
        ));
        return;
      }
      if (kind == 'ride_assigned') {
        final ride = _activeFromTracking(map);
        final rideId = ride['id']?.toString();
        if (rideId == null) return;
        final active = [
          ...current.activeRides.where((r) => r['id']?.toString() != rideId),
          ride,
        ];
        emit(current.copyWith(
          activeRides: active,
          pendingRides: current.pendingRides
              .where((r) => !(r is Map && r['id']?.toString() == rideId))
              .toList(),
          notice: 'Ride confirmed.',
        ));
        return;
      }
      if (kind == 'ride_update') {
        final status = (map['status'] ?? '').toString();
        final rideId = map['ride_id']?.toString();
        if (rideId == null) return;
        final pending = current.pendingRides
            .where((r) => !(r is Map && r['id']?.toString() == rideId))
            .toList();
        if (status == 'cancelled' || status == 'completed') {
          emit(current.copyWith(
            pendingRides: pending,
            activeRides: current.activeRides
                .where((r) => r['id']?.toString() != rideId)
                .toList(),
            notice: status == 'cancelled'
                ? 'The ride was cancelled.'
                : 'Ride completed.',
          ));
          return;
        }
        if (status == 'accepted' ||
            status == 'picked_up' ||
            status == 'in_progress') {
          final ride = _activeFromTracking(map);
          emit(current.copyWith(
            pendingRides: pending,
            activeRides: [
              ...current.activeRides
                  .where((r) => r['id']?.toString() != rideId),
              ride,
            ],
          ));
        }
        return;
      }
      if (kind == 'payment_received') {
        final rideId = map['ride_id']?.toString() ?? map['id']?.toString();
        if (rideId == null) return;
        emit(current.copyWith(
          activeRides: current.activeRides
              .where((r) => r['id']?.toString() != rideId)
              .toList(),
          notice: 'Payment received. Ride completed.',
        ));
        return;
      }
      if (kind == 'ride_cancelled') {
        final rideId = map['ride_id']?.toString();
        if (rideId == null) return;
        emit(current.copyWith(
          pendingRides: current.pendingRides
              .where((r) => !(r is Map && r['id']?.toString() == rideId))
              .toList(),
          activeRides: current.activeRides
              .where((r) => r['id']?.toString() != rideId)
              .toList(),
          notice: 'The ride was cancelled.',
        ));
      }
    });
  }

  void _syncSocket(bool online) {
    final token = DriverApiService.token;
    final driverId = DriverApiService.driverId;
    if (online && token != null && token.isNotEmpty && driverId != null) {
      realtime.connect(driverId, token, (data) {
        if (!isClosed) add(DriverRealtimeEvent(data));
      });
    } else {
      realtime.disconnect();
    }
  }

  bool get isRealtimeConnected => realtime.isConnected;

  List<Map<String, dynamic>> _maps(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => item.cast<String, dynamic>())
        .toList();
  }

  Map<String, dynamic> _activeFromTracking(Map<String, dynamic> data) {
    return {
      ...data,
      'id': data['ride_id']?.toString(),
      'estimated_fare': data['estimated_fare'] ?? data['final_fare'] ?? 0,
    };
  }

  @override
  Future<void> close() {
    realtime.disconnect();
    return super.close();
  }
}
