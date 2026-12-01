import '../../services/api_service.dart';
import '../../domain/entities/customer.dart';
import '../../domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  @override
  Future<String?> login(String email, String password) =>
      ApiService.login(email, password);

  @override
  Future<String?> register(
          String name, String email, String phone, String password,
          {ImagePayload? profilePicture}) =>
      ApiService.register(
          name: name,
          email: email,
          phone: phone,
          password: password,
          profilePicture: profilePicture);

  @override
  Future<Customer?> fetchMe() async {
    await ApiService.fetchMe();
    final raw = ApiService.currentCustomer;
    return raw == null ? null : Customer.fromJson(raw);
  }

  Future<Map<String, dynamic>?> wallet() => ApiService.wallet();

  @override
  String? get token => ApiService.token;

  @override
  void logout() => ApiService.logout();
}
