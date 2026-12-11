import 'package:flutter/foundation.dart';

abstract final class AppConfig {
  static const brand = 'Stylish English Academy';

  static const _override = String.fromEnvironment('API_URL');

  /// Pass --dart-define=API_URL=... to override (required for real phones and
  /// production). Otherwise: browser / Windows / macOS / Linux / iOS simulator
  /// use localhost, and the Android emulator uses 10.0.2.2 (its alias for the PC).
  static String get apiUrl {
    if (_override.isNotEmpty) return _override;
    if (kIsWeb) return 'http://localhost:8000';
    return defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8000'
        : 'http://localhost:8000';
  }
}
