part of 'driver_bloc.dart';

abstract class DriverState extends Equatable {
  const DriverState();
  @override
  List<Object?> get props => [];
}

class DriverInitial extends DriverState {
  const DriverInitial();
}

class DriverLoading extends DriverState {
  const DriverLoading();
}

class DriverReady extends DriverState {
  final Map<String, dynamic>? driver;
  final List<dynamic> pendingRides;
  final List<Map<String, dynamic>> activeRides;
  final bool isOnline;
  final String? error;
  final String? notice;

  const DriverReady({
    required this.driver,
    required this.pendingRides,
    required this.activeRides,
    required this.isOnline,
    this.error,
    this.notice,
  });

  DriverReady copyWith({
    Map<String, dynamic>? driver,
    List<dynamic>? pendingRides,
    List<Map<String, dynamic>>? activeRides,
    bool? isOnline,
    String? error,
    String? notice,
  }) {
    return DriverReady(
      driver: driver ?? this.driver,
      pendingRides: pendingRides ?? this.pendingRides,
      activeRides: activeRides ?? this.activeRides,
      isOnline: isOnline ?? this.isOnline,
      error: error,
      notice: notice,
    );
  }

  @override
  List<Object?> get props =>
      [driver, pendingRides, activeRides, isOnline, error, notice];
}

class DriverFailure extends DriverState {
  final String message;
  const DriverFailure(this.message);
  @override
  List<Object?> get props => [message];
}
