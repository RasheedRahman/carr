import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../domain/usecases/ride_usecases.dart';

part 'history_state.dart';

class HistoryCubit extends Cubit<HistoryState> {
  final MyRides myRides;
  final RateRide rateRide;

  HistoryCubit({required this.myRides, required this.rateRide}) : super(const HistoryInitial());

  Future<String?> rate(String rideId, int rating) async {
    final result = await rateRide(rideId, rating, null);
    if (result['error'] != null) {
      return result['error'].toString();
    }
    await load();
    return null;
  }

  Future<void> load() async {
    emit(const HistoryLoading());
    try {
      final rides = await myRides();
      emit(HistoryLoaded(rides));
    } catch (_) {
      emit(const HistoryFailure('Could not load rides'));
    }
  }
}
