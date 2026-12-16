import 'package:dio/dio.dart';
import '../config.dart';

class ApiException implements Exception {
  final String message;
  final int? status;
  ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

/// Thin HTTP client. All methods return decoded JSON maps or throw [ApiException].
class Api {
  Api() {
    _dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (apiUrl.isEmpty) {
        h.reject(DioException(requestOptions: o, type: DioExceptionType.connectionError));
        return;
      }
      o.baseUrl = apiUrl;
      if (token != null) o.headers['Authorization'] = 'Bearer $token';
      h.next(o);
    }));
  }

  final Dio _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 15)));
  String? token;
  void Function()? onUnauthorized;

  Future<Map<String, dynamic>> get(String path, [Map<String, dynamic>? query]) => _send(() => _dio.get(path, queryParameters: query));
  Future<Map<String, dynamic>> post(String path, [Object? body]) => _send(() => _dio.post(path, data: body ?? {}));
  Future<Map<String, dynamic>> patch(String path, [Object? body]) => _send(() => _dio.patch(path, data: body ?? {}));
  Future<Map<String, dynamic>> delete(String path) => _send(() => _dio.delete(path));

  Future<Map<String, dynamic>> _send(Future<Response> Function() call) async {
    try {
      final res = await call();
      final data = res.data;
      return data is Map<String, dynamic> ? data : <String, dynamic>{};
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401) onUnauthorized?.call();
      final data = e.response?.data;
      final msg = data is Map && data['error'] is String
          ? data['error'] as String
          : (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout)
              ? (apiUrl.isEmpty ? 'Enter the server address first' : 'Could not reach the server')
              : 'Something went wrong';
      throw ApiException(msg, status);
    }
  }
}
