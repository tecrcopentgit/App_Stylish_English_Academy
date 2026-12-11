import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStore {
  static const _key = 'refresh_token';
  final _storage = const FlutterSecureStorage();

  Future<String?> readRefresh() => _storage.read(key: _key);
  Future<void> writeRefresh(String value) => _storage.write(key: _key, value: value);
  Future<void> clear() => _storage.delete(key: _key);
}
