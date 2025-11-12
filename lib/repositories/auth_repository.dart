import 'package:safevege/config/api_service.dart';

class AuthRepository {
  final _api = ApiService.dio;

  Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      final res = await _api.post(
        '/shops/login',
        data: {
          'username': username,
          'password': password,
        },
      );

      // ✅ แปลง response เป็น Map
      final data = res.data as Map<String, dynamic>;

      return data;
    } catch (e) {
      throw Exception("Login failed: $e");
    }
  }
}
