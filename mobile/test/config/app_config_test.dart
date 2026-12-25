import 'package:flutter_test/flutter_test.dart';

import 'package:sadguru_catering/config/app_config.dart';
import 'package:sadguru_catering/config/environment.dart';

void main() {
  test('development configuration is identified correctly', () {
    const config = AppConfig(
      environment: AppEnvironment.development,
      apiBaseUrl: 'http://127.0.0.1:3000/api/v1',
    );

    expect(config.isDevelopment, isTrue);
    expect(config.isProduction, isFalse);
    expect(config.apiBaseUrl, 'http://127.0.0.1:3000/api/v1');
    expect(config.validate, returnsNormally);
    expect(
      () => config.validate(requireProduction: true),
      throwsFormatException,
    );
  });

  test('production configuration is identified correctly', () {
    const config = AppConfig(
      environment: AppEnvironment.production,
      apiBaseUrl: 'https://api.example.invalid/api/v1',
    );

    expect(config.isDevelopment, isFalse);
    expect(config.isProduction, isTrue);
    expect(config.apiBaseUrl, 'https://api.example.invalid/api/v1');
    expect(config.validate, returnsNormally);
  });

  test('production rejects missing, insecure and malformed API URLs', () {
    for (final url in [
      '',
      'http://api.example.invalid/api/v1',
      'http://127.0.0.1:3000/api/v1',
      'https://user:password@api.example.invalid/api/v1',
      'https://api.example.invalid/api/v1?token=test',
      'https://api.example.invalid/api/v1#fragment',
      'https://api.example.invalid/wrong',
      '/api/v1',
    ]) {
      final config = AppConfig(
        environment: AppEnvironment.production,
        apiBaseUrl: url,
      );
      expect(config.validate, throwsFormatException, reason: url);
    }
  });

  test('development permits USB or emulator HTTP but not remote HTTP', () {
    for (final host in ['127.0.0.1', 'localhost', '10.0.2.2', '[::1]']) {
      final config = AppConfig(
        environment: AppEnvironment.development,
        apiBaseUrl: 'http://$host:38932/api/v1',
      );
      expect(config.validate, returnsNormally, reason: host);
    }
    const config = AppConfig(
      environment: AppEnvironment.development,
      apiBaseUrl: 'http://api.example.invalid/api/v1',
    );
    expect(config.validate, throwsFormatException);
  });
}
