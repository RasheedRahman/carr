import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../domain/usecases/auth_usecases.dart';

part 'wallet_state.dart';

class WalletCubit extends Cubit<WalletState> {
  final GetWallet getWallet;
  WalletCubit({required this.getWallet}) : super(const WalletInitial());

  Future<void> load() async {
    emit(const WalletLoading());
    try {
      final data = await getWallet();
      emit(WalletLoaded(data ?? {}));
    } catch (_) {
      emit(const WalletFailure('Could not load wallet'));
    }
  }
}
