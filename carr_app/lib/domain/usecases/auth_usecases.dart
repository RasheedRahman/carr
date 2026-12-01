import '../entities/customer.dart';
import '../repositories/auth_repository.dart';
import '../../services/api_service.dart' show ImagePayload;

class Login {
  final AuthRepository repo;
  Login(this.repo);

  Future<String?> call(String email, String password) =>
      repo.login(email, password);
}

class Register {
  final AuthRepository repo;
  Register(this.repo);

  Future<String?> call(
          String name, String email, String phone, String password,
          {ImagePayload? profilePicture}) =>
      repo.register(name, email, phone, password,
          profilePicture: profilePicture);
}

class FetchMe {
  final AuthRepository repo;
  FetchMe(this.repo);

  Future<Customer?> call() => repo.fetchMe();
}

class Logout {
  final AuthRepository repo;
  Logout(this.repo);

  void call() => repo.logout();
}

class GetToken {
  final AuthRepository repo;
  GetToken(this.repo);

  String? call() => repo.token;
}

class GetWallet {
  final AuthRepository repo;
  GetWallet(this.repo);

  Future<Map<String, dynamic>?> call() => repo.wallet();
}
