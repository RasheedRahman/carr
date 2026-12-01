part of 'earnings_cubit.dart';

abstract class EarningsState extends Equatable {
  const EarningsState();
  @override
  List<Object?> get props => [];
}

class EarningsInitial extends EarningsState {
  const EarningsInitial();
}

class EarningsLoading extends EarningsState {
  const EarningsLoading();
}

class EarningsLoaded extends EarningsState {
  final List<dynamic> rides;
  const EarningsLoaded(this.rides);
  @override
  List<Object?> get props => [rides];
}

class EarningsFailure extends EarningsState {
  final String message;
  const EarningsFailure(this.message);
  @override
  List<Object?> get props => [message];
}
