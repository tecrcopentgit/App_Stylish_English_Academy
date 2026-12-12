import 'package:flutter/foundation.dart';

abstract final class AppConfig {
  static const brand = 'Stylish English Academy';

  static const _override = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://app-stylish-english-academy.onrender.com',
  );

  static String get apiUrl => _override;
}
