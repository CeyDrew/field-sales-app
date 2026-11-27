import 'package:dio/dio.dart';
import 'package:field_sales/core/network/api_failure.dart';
import 'package:field_sales/features/auth/domain/auth_models.dart';

/// Talks to `/api/v1/auth`. Uses a Dio without the auth interceptor so a
/// refresh can never recurse into another refresh.
class AuthApi {
  AuthApi(this._dio);

  final Dio _dio;

  Future<AuthSession> login(String email, String password) => _session(
    '/api/v1/auth/login',
    {'email': email, 'password': password},
  );

  Future<AuthSession> refresh(String refreshToken) =>
      _session('/api/v1/auth/refresh', {'refreshToken': refreshToken});

  Future<void> logout(String refreshToken) async {
    try {
      await _dio.post<void>(
        '/api/v1/auth/logout',
        data: {'refreshToken': refreshToken},
      );
    } on DioException catch (e) {
      throw ApiFailure.from(e);
    }
  }

  Future<AuthSession> _session(String path, Map<String, String> body) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: body);
      return AuthSession.fromJson(response.data!);
    } on DioException catch (e) {
      throw ApiFailure.from(e);
    }
  }
}
