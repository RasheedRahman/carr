part of 'booking_bloc.dart';

abstract class BookingState extends Equatable {
  const BookingState();
  @override
  List<Object?> get props => [];
}

class BookingInitial extends BookingState {
  const BookingInitial();
}

class BookingEstimating extends BookingState {
  const BookingEstimating();
}

class BookingSubmitting extends BookingState {
  const BookingSubmitting();
}

class BookingEstimated extends BookingState {
  final Map<String, dynamic> estimate;
  const BookingEstimated(this.estimate);
  @override
  List<Object?> get props => [estimate];
}

class BookingSuccess extends BookingState {
  final Map<String, dynamic> result;
  const BookingSuccess(this.result);
  @override
  List<Object?> get props => [result];
}

class BookingFailure extends BookingState {
  final String message;
  const BookingFailure(this.message);
  @override
  List<Object?> get props => [message];
}
