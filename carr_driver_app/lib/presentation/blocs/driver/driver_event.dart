part of 'driver_bloc.dart';

abstract class DriverEvent extends Equatable {
  const DriverEvent();
  @override
  List<Object?> get props => [];
}

class RefreshDriver extends DriverEvent {
  const RefreshDriver();
}

class RefreshPendingRides extends DriverEvent {
  const RefreshPendingRides();
}

class ToggleOnline extends DriverEvent {
  final bool value;
  const ToggleOnline(this.value);
  @override
  List<Object?> get props => [value];
}

class SharePosition extends DriverEvent {
  final double lat;
  final double lng;
  const SharePosition(this.lat, this.lng);
  @override
  List<Object?> get props => [lat, lng];
}

class AcceptRide extends DriverEvent {
  final Map<String, dynamic> ride;
  const AcceptRide(this.ride);
  @override
  List<Object?> get props => [ride];
}

class DeclineRide extends DriverEvent {
  final Map<String, dynamic> ride;
  const DeclineRide(this.ride);
  @override
  List<Object?> get props => [ride];
}

class RidePinVerified extends DriverEvent {
  final Map<String, dynamic> ride;
  const RidePinVerified(this.ride);
  @override
  List<Object?> get props => [ride];
}

class CompleteRide extends DriverEvent {
  final Map<String, dynamic> ride;
  const CompleteRide(this.ride);
  @override
  List<Object?> get props => [ride];
}

class ClearDriverNotice extends DriverEvent {
  const ClearDriverNotice();
}

class ClearDriverError extends DriverEvent {
  const ClearDriverError();
}

class DriverRealtimeEvent extends DriverEvent {
  final Map<String, dynamic> data;
  const DriverRealtimeEvent(this.data);
  @override
  List<Object?> get props => [data];
}
