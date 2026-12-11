import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../security/token_store.dart';

final apiProvider = Provider((ref) => ApiClient(TokenStore()));

BaseOptions _options() => BaseOptions(
      baseUrl: '${AppConfig.apiUrl}/api/v1',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
    );

class ApiClient {
  ApiClient(this.tokens) {
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (_access != null) options.headers['Authorization'] = 'Bearer $_access';
      handler.next(options);
    }, onError: (error, handler) async {
      final request = error.requestOptions;
      final retryable = error.response?.statusCode == 401 &&
          request.extra['retried'] != true &&
          !request.path.startsWith('/auth/login');
      if (!retryable) return handler.next(error);
      try {
        if (!await refresh()) return handler.next(error);
        request.extra['retried'] = true;
        handler.resolve(await dio.fetch(request));
      } on DioException catch (e) {
        handler.next(e);
      }
    }));
  }

  final TokenStore tokens;
  final Dio dio = Dio(_options());
  final Dio _plain = Dio(_options());
  String? _access;
  Future<bool>? _refreshing;

  Future<void> setTokens(String access, String refreshToken) async {
    _access = access;
    await tokens.writeRefresh(refreshToken);
  }

  Future<void> clear() async {
    _access = null;
    await tokens.clear();
  }

  /// Single flight: refresh tokens rotate, so parallel refreshes would sign the user out.
  Future<bool> refresh() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<bool> _refresh() async {
    final token = await tokens.readRefresh();
    if (token == null) return false;
    try {
      final response = await _plain.post('/auth/refresh/', data: {'refresh': token});
      await setTokens(response.data['access'] as String, response.data['refresh'] as String);
      return true;
    } on DioException catch (e) {
      if (e.response?.statusCode != 401) rethrow;
      await clear();
      return false;
    }
  }
}

/// Thrown when someone signs in to the wrong app (for example a student in the Admin app).
class WrongApp implements Exception {
  const WrongApp(this.message);

  final String message;
}

String errorMessage(Object error) {
  if (error is WrongApp) return error.message;
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['error'] is Map) return '${data['error']['detail']}';
    return 'Cannot reach the server. Check your connection and try again.';
  }
  return 'Something went wrong.';
}

/// Reads any API path and returns the decoded JSON. The server decides what this user may see.
final jsonProvider = FutureProvider.autoDispose.family<dynamic, String>((ref, path) async {
  final response = await ref.read(apiProvider).dio.get(path);
  return response.data;
});

List<Map<String, dynamic>> rowsOf(dynamic data) =>
    List<Map<String, dynamic>>.from((data is Map ? data['results'] : data) as List);
