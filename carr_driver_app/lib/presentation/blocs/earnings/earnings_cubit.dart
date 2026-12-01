import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../domain/usecases/driver_usecases.dart';

part 'earnings_state.dart';

class EarningsCubit extends Cubit<EarningsState> {
  final CompletedRides completedRides;

  EarningsCubit({required this.completedRides})
      : super(const EarningsInitial());

  Future<void> load() async {
    emit(const EarningsLoading());
    try {
      final rides = await completedRides();
      emit(EarningsLoaded(rides));
    } catch (_) {
      emit(const EarningsFailure('Could not load earnings'));
    }
  }
}
