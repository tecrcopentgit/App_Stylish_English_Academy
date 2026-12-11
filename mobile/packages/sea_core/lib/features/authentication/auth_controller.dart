import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_kind.dart';
import '../../core/network/api_client.dart';

class AppUser {
  const AppUser({required this.name, required this.role, required this.roleName, required this.permissions, this.mustChangePassword = false});

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        name: json['full_name'] as String,
        role: json['role'] as String?,
        roleName: json['role_name'] as String?,
        permissions: Set<String>.from(json['permissions'] as List),
        mustChangePassword: json['must_change_password'] == true,
      );

  final String name;
  final String? role;
  final String? roleName;
  final Set<String> permissions;
  final bool mustChangePassword;

  bool get isFamily => role == 'student' || role == 'parent';
  bool get isAdmin => permissions.contains('dashboard.view');
  bool can(String code) => permissions.contains(code);
  bool fits(AppKind kind) => kind.accepts(family: isFamily, admin: isAdmin);
}

final authProvider = AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);

class AuthController extends AsyncNotifier<AppUser?> {
  ApiClient get _api => ref.read(apiProvider);

  @override
  Future<AppUser?> build() async {
    try {
      if (!await _api.refresh()) return null;
      final response = await _api.dio.get('/auth/me/');
      final user = AppUser.fromJson(response.data as Map<String, dynamic>);
      if (!user.fits(ref.read(appKindProvider))) {
        await _api.clear(); // signed in earlier on another app
        return null;
      }
      return user;
    } catch (_) {
      return null; // offline or expired: show the login screen
    }
  }

  Future<void> _signedIn(dynamic data) async {
    final user = AppUser.fromJson(data['user'] as Map<String, dynamic>);
    final kind = ref.read(appKindProvider);
    if (!user.fits(kind)) {
      throw WrongApp(kind.wrongAppMessage);
    }
    await _api.setTokens(data['access'] as String, data['refresh'] as String);
    state = AsyncData(user);
  }

  /// These throw on failure so the screen can show the reason.
  Future<void> login(String identifier, String password) async =>
      _signedIn((await _api.dio.post('/auth/login/', data: {'identifier': identifier, 'password': password})).data);

  Future<void> register({
    required String type,
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async =>
      _signedIn((await _api.dio.post('/auth/register/', data: {
        'account_type': type,
        'full_name': name,
        if (email.isNotEmpty) 'email': email,
        if (phone.isNotEmpty) 'phone': phone,
        'password': password,
      }))
          .data);

  Future<String> forgotPassword(String email) async =>
      (await _api.dio.post('/auth/forgot-password/', data: {'email': email})).data['detail'] as String;

  /// Used on the forced password screen. The server then lets the new password sign in normally.
  Future<void> changePassword(String current, String next) async {
    await _api.dio.post('/accounts/change-password/', data: {'current': current, 'password': next});
    await logout();
  }

  Future<void> logout() async {
    try {
      final refresh = await _api.tokens.readRefresh();
      if (refresh != null) await _api.dio.post('/auth/logout/', data: {'refresh': refresh});
    } catch (_) {
      // Still sign out on this device if the server cannot be reached.
    }
    await _api.clear();
    state = const AsyncData(null);
  }
}
