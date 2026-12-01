part of 'history_cubit.dart';

abstract class HistoryState extends Equatable {
  const HistoryState();
  @override
  List<Object?> get props => [];
}

class HistoryInitial extends HistoryState {
  const HistoryInitial();
}

class HistoryLoading extends HistoryState {
  const HistoryLoading();
}

class HistoryLoaded extends HistoryState {
  final List<dynamic> rides;
  const HistoryLoaded(this.rides);
  @override
  List<Object?> get props => [rides];
}

class HistoryFailure extends HistoryState {
  final String message;
  const HistoryFailure(this.message);
  @override
  List<Object?> get props => [message];
}
