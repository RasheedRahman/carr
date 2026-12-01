import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../domain/entities/customer.dart';
import '../../../domain/usecases/auth_usecases.dart';

part 'profile_state.dart';

class ProfileCubit extends Cubit<ProfileState> {
  final FetchMe fetchMe;
  final Logout logout;

  ProfileCubit({required this.fetchMe, required this.logout})
      : super(const ProfileInitial());

  Future<void> load() async {
    emit(const ProfileLoading());
    try {
      final customer = await fetchMe();
      if (customer == null) {
        emit(const ProfileFailure('Could not load profile'));
      } else {
        emit(ProfileLoaded(customer));
      }
    } catch (_) {
      emit(const ProfileFailure('Could not load profile'));
    }
  }

  void signOut() {
    logout();
    emit(const ProfileInitial());
  }
}
