import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../domain/usecases/ride_usecases.dart';

part 'booking_event.dart';
part 'booking_state.dart';

class BookingBloc extends Bloc<BookingEvent, BookingState> {
  final EstimateRide estimateRide;
  final BookRide bookRide;

  BookingBloc({required this.estimateRide, required this.bookRide})
      : super(const BookingInitial()) {
    on<EstimateRequest>((event, emit) async {
      emit(const BookingEstimating());
      try {
        final data = await estimateRide(
            pickupLat: event.pickupLat,
            pickupLng: event.pickupLng,
            dropLat: event.dropLat,
            dropLng: event.dropLng,
            rideType: event.rideType,
            vehicleCategory: event.vehicleCategory);
        emit(BookingEstimated(data));
      } catch (_) {
        emit(const BookingFailure('Estimate failed'));
      }
    });
    on<BookRequest>((event, emit) async {
      emit(const BookingSubmitting());
      try {
        final result = await bookRide(
            pickup: event.pickup,
            drop: event.drop,
            pickupTitle: event.pickupTitle,
            dropTitle: event.dropTitle,
            pickupLat: event.pickupLat,
            pickupLng: event.pickupLng,
            dropLat: event.dropLat,
            dropLng: event.dropLng,
            rideType: event.rideType,
            fare: event.fare,
            payment: event.payment,
            distanceKm: event.distanceKm,
            durationMinutes: event.durationMinutes,
            scheduledFor: event.scheduledFor,
            vehicleCategory: event.vehicleCategory);
        emit(BookingSuccess(result));
      } catch (_) {
        emit(const BookingFailure('Booking failed'));
      }
    });
    on<ResetBooking>((event, emit) => emit(const BookingInitial()));
  }
}
