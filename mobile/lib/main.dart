import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app/sadguru_app.dart';
import 'config/app_config.dart';
import 'config/environment.dart';
import 'core/network/api_client.dart';

const _environmentName = String.fromEnvironment(
  'APP_ENV',
  defaultValue: 'production',
);

const _apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: '');

AppEnvironment _parseEnvironment(String value) {
  switch (value) {
    case 'production':
      return AppEnvironment.production;
    case 'development':
      return AppEnvironment.development;
    default:
      throw StateError('Unsupported APP_ENV: $value');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig(
    environment: _parseEnvironment(_environmentName),
    apiBaseUrl: _apiBaseUrl,
  );

  try {
    config.validate(requireProduction: kReleaseMode);
  } on FormatException {
    runApp(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Invalid server configuration. Contact the administrator.\n'
                  'సర్వర్ కాన్ఫిగరేషన్ తప్పుగా ఉంది. నిర్వాహకుడిని సంప్రదించండి.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }

  final apiClient = await ApiClient.create(baseUrl: config.apiBaseUrl);

  runApp(SadguruApp(config: config, apiClient: apiClient));
}
