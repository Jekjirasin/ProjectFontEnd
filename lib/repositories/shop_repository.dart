import 'package:dio/dio.dart';
import 'package:safevege/config/api_service.dart';

class ShopRepository {
  final Dio _api = ApiService.dio;

  /// ยิง POST /shops/register แล้วคืนข้อความจาก backend
  Future<String> registerShop({
    required String ownerFname,
    required String ownerLname,
    required String username,
    required String password,
    required String shopName,
    required String location,
    required String amper,
    required String houseNumber,
    required String moo,
    required String street,
    required String tumbon,
    required String province,
    required String phone,
  }) async {
    try {
      final res = await _api.post(
        '/shops/register',
        data: {
          "ownerFname": ownerFname,
          "ownerLname": ownerLname,
          "username": username,
          "password": password,
          "shopName": shopName,
          "location": location,
          "amper": amper,
          "houseNumber": houseNumber,
          "moo": moo,
          "street": street,
          "tumbon": tumbon,
          "province": province,
          "phone": phone,
        },
      );
      // backend ตอบเป็นข้อความล้วน: "register success"
      return res.data.toString();
    } on DioException catch (e) {
      // รวมข้อความจากฝั่ง server ถ้ามี
      final server = e.response?.data?.toString();
      throw Exception(server ?? e.message ?? 'Network error');
    } catch (e) {
      throw Exception('Register failed: $e');
    }
  }
}
