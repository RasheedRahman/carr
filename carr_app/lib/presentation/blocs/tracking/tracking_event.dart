part of 'tracking_bloc.dart';

abstract class TrackingEvent extends Equatable {
  const TrackingEvent();
  @override
  List<Object?> get props => [];
}

class LoadTracking extends TrackingEvent {
  final String rideId;
  const LoadTracking(this.rideId);
  @override
  List<Object?> get props => [rideId];
}

class TrackingUpdated extends TrackingEvent {
  final Map<String, dynamic> data;
  const TrackingUpdated(this.data);
  @override
  List<Object?> get props => [data];
}

class TrackingRouteUpdated extends TrackingEvent {
  final Map<String, dynamic> data;
  const TrackingRouteUpdated(this.data);
  @override
  List<Object?> get props => [data];
}

class SubmitRating extends TrackingEvent {
  final int rating;
  final String? comment;
  const SubmitRating({required this.rating, this.comment});
  @override
  List<Object?> get props => [rating, comment];
}

class SendSosEvent extends TrackingEvent {
  final String rideId;
  final String? description;
  final double? lat;
  final double? lng;
  const SendSosEvent(
      {required this.rideId, this.description, this.lat, this.lng});
  @override
  List<Object?> get props => [rideId, description, lat, lng];
}

class CreateShareLinkEvent extends TrackingEvent {
  final String rideId;
  const CreateShareLinkEvent(this.rideId);
  @override
  List<Object?> get props => [rideId];
}

class CancelTracking extends TrackingEvent {
  final String rideId;
  const CancelTracking(this.rideId);
  @override
  List<Object?> get props => [rideId];
}

class PayRideEvent extends TrackingEvent {
  final String rideId;
  const PayRideEvent(this.rideId);
  @override
  List<Object?> get props => [rideId];
}
