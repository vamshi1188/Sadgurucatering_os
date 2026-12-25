import 'environment.dart';

class AppConfig {
  const AppConfig({required this.environment, required this.apiBaseUrl});

  final AppEnvironment environment;
  final String apiBaseUrl;

  bool get isDevelopment => environment == AppEnvironment.development;

  bool get isProduction => environment == AppEnvironment.production;

  /// Validate before creating any authenticated HTTP client.
  void validate({bool requireProduction = false}) {
    if (requireProduction && !isProduction) {
      throw const FormatException('Release builds require production mode.');
    }
    final uri = Uri.tryParse(apiBaseUrl);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path != '/api/v1' && uri.path != '/api/v1/')) {
      throw const FormatException('Configure an explicit API base URL.');
    }
    if (uri.scheme == 'https') return;
    const localHosts = {'127.0.0.1', 'localhost', '::1', '10.0.2.2'};
    if (isDevelopment &&
        uri.scheme == 'http' &&
        localHosts.contains(uri.host)) {
      return;
    }
    throw const FormatException('HTTPS is required outside local development.');
  }
}
