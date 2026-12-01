import '../entities/customer.dart';
import '../../services/api_service.dart' show ImagePayload;

abstract class AuthRepository {
  Future<String?> login(String email, String password);
  Future<String?> register(
      String name, String email, String phone, String password,
      {ImagePayload? profilePicture});
  Future<Customer?> fetchMe();
  Future<Map<String, dynamic>?> wallet();
  String? get token;
  void logout();
}
