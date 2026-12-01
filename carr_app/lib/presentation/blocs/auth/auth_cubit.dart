import 'dart:async';
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../domain/usecases/auth_usecases.dart';
import '../../../services/api_service.dart' show ApiService, ImagePayload;

part 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  final Login login;
  final Register register;
  final FetchMe fetchMe;
  final Logout logout;
  final GetToken getToken;

  AuthCubit(
      {required this.login,
      required this.register,
      required this.fetchMe,
      required this.logout,
      required this.getToken})
      : super(AuthInitial()) {
    _checkToken();
  }

  void _checkToken() {
    final token = getToken();
    if (token != null && token.isNotEmpty) {
      emit(AuthLoggedIn());
    } else {
      emit(AuthUnauthenticated());
    }
  }

  Future<void> submitLogin(String email, String password) async {
    emit(AuthLoading());
    try {
      final error = await login(email, password);
      if (error != null) {
        emit(AuthFailure(error));
      } else {
        await fetchMe();
        emit(AuthLoggedIn());
      }
    } catch (e) {
      emit(AuthFailure(_networkError(e)));
    }
  }

  Future<void> submitRegister(
      String name, String email, String phone, String password,
      {ImagePayload? profilePicture}) async {
    emit(AuthLoading());
    try {
      final error = await register(name, email, phone, password,
          profilePicture: profilePicture);
      if (error != null) {
        emit(AuthFailure(error));
      } else {
        await fetchMe();
        emit(AuthLoggedIn());
      }
    } catch (_) {
      emit(const AuthFailure('Registration failed'));
    }
  }

  void signOut() {
    logout();
    emit(AuthUnauthenticated());
  }

  /// Without this a refused connection surfaces as a bare "Login failed", which
  /// hides the real problem (usually `localhost` on a physical device).
  static String _networkError(Object e) {
    final host = Uri.tryParse(ApiService.baseUrl)?.authority ?? '';
    if (e is TimeoutException) {
      return 'Server at $host did not respond. Check the backend is running.';
    }
    if (e is SocketException) {
      return 'Cannot reach $host. Point the app at your computer\'s Wi-Fi IP '
          'using the Server field below.';
    }
    return 'Login failed: $e';
  }
}
