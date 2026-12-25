import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/network/api_client.dart';

void main() {
  const url = String.fromEnvironment('API_BASE_URL');
  test(
    'ApiClient reaches the explicitly configured API health endpoint',
    () async {
      final client = ApiClient(baseUrl: url);

      final response = await client.get<Map<String, dynamic>>(
        '/health',
        parser: (data) => data as Map<String, dynamic>,
      );

      expect(response.data['status'], 'ok');
      expect(response.requestId, isNotNull);
      expect(response.requestId, isNotEmpty);
    },
    skip: url.isEmpty
        ? 'Supply an isolated API_BASE_URL to exercise HTTP health.'
        : false,
    timeout: const Timeout(Duration(seconds: 20)),
  );
}
