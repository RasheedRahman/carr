part of 'booking_bloc.dart';

abstract class BookingEvent extends Equatable {
  const BookingEvent();
  @override
  List<Object?> get props => [];
}

class EstimateRequest extends BookingEvent {
  final double pickupLat, pickupLng, dropLat, dropLng;
  final String rideType;
  final String vehicleCategory;
  const EstimateRequest(
      {required this.pickupLat,
      required this.pickupLng,
      required this.dropLat,
      required this.dropLng,
      required this.rideType,
      this.vehicleCategory = 'sedan'});
  @override
  List<Object?> get props =>
      [pickupLat, pickupLng, dropLat, dropLng, rideType, vehicleCategory];
}

class BookRequest extends BookingEvent {
  final String pickup, drop;
  final String? pickupTitle, dropTitle;
  final double pickupLat, pickupLng, dropLat, dropLng;
  final String rideType;
  final double fare;
  final String payment;
  final double? distanceKm;
  final int? durationMinutes;
  final DateTime? scheduledFor;
  final String vehicleCategory;
  const BookRequest(
      {required this.pickup,
      required this.drop,
      this.pickupTitle,
      this.dropTitle,
      required this.pickupLat,
      required this.pickupLng,
      required this.dropLat,
      required this.dropLng,
      required this.rideType,
      required this.fare,
      required this.payment,
      this.distanceKm,
      this.durationMinutes,
      this.scheduledFor,
      this.vehicleCategory = 'sedan'});
  @override
  List<Object?> get props => [
        pickup,
        drop,
        pickupTitle,
        dropTitle,
        pickupLat,
        pickupLng,
        dropLat,
        dropLng,
        rideType,
        fare,
        payment,
        distanceKm,
        durationMinutes,
        scheduledFor,
        vehicleCategory
      ];
}

class ResetBooking extends BookingEvent {
  const ResetBooking();
}
