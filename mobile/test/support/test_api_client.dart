import 'dart:convert';
import 'dart:typed_data';

import 'workforce_fixture.dart';
import 'dashboard_fixture.dart';

import 'package:dio/dio.dart';
import 'package:sadguru_catering/core/network/api_client.dart';

ApiClient createTestApiClient({
  bool includeTestEvent = false,
  void Function(RequestOptions options)? onRequest,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test.invalid'));
  dio.httpClientAdapter = _DashboardResponseAdapter(
    includeTestEvent: includeTestEvent,
    onRequest: onRequest,
  );
  return ApiClient(baseUrl: 'http://test.invalid', dio: dio);
}

class _DashboardResponseAdapter implements HttpClientAdapter {
  _DashboardResponseAdapter({
    required this.includeTestEvent,
    required this.onRequest,
  });

  bool includeTestEvent;
  final void Function(RequestOptions options)? onRequest;

  static const _eventJson = '''
{
  "id": 42,
  "title": "Wedding Reception",
  "event_date": "2026-09-20",
  "venue": "Sadguru Function Hall",
  "guest_count": 500,
  "status": "upcoming",
  "created_at": "2026-09-01T10:00:00Z",
  "updated_at": "2026-09-01T10:00:00Z"
}
''';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    onRequest?.call(options);
    final isEventListRequest = options.path == '/events';
    final isEventDetailsRequest =
        options.path.startsWith('/events/') && options.path != '/events/';
    final isFinancialsRequest = options.path.endsWith('/financials');
    final isFinanceReportRequest = options.path.endsWith('/finance/summary');
    final isUserListRequest = options.path == '/users';

    final String responseBody;

    if (options.path == '/auth/login') {
      responseBody = jsonEncode({
        'data': {
          'token': 'test-owner-token',
          'user': {
            'id': 1,
            'username': 'admin',
            'role': 'owner',
            'must_change_password': false,
          },
        },
      });
    } else if (options.path == '/auth/logout') {
      responseBody = '{"data":{}}';
    } else if (options.path.startsWith('/dashboard/') &&
        options.path != '/dashboard/summary') {
      responseBody = jsonEncode({
        'data': dashboardFixture(options, includeEvent: includeTestEvent),
      });
    } else if (options.path == '/owners/statement') {
      responseBody = '{"data":{"summary":{"current":"0.00","total_manual":"0.00","unclassified":"0.00","people":[]},"page":{"total":0,"rows":[]}}}';
    } else if (options.path.endsWith('/serving')) {
      responseBody = '{"data":{"group":null}}';
    } else if (options.path == '/events/42/workers') {
      final workers = workforceData(
        RequestOptions(path: '/events/12/workers'),
      ) as Map<String, dynamic>;
      workers['event_id'] = 42;
      workers['workers'][0]['event_id'] = 42;
      responseBody = jsonEncode({'data': workers});
    } else if (options.path.startsWith('/workers') ||
        options.path == '/events/12/workers') {
      responseBody = jsonEncode({'data': workforceData(options)});
    } else if (isEventListRequest && options.method == 'POST') {
      includeTestEvent = true;
      responseBody = '{"data":$_eventJson}';
    } else if (includeTestEvent && isEventListRequest) {
      responseBody = '{"data":[$_eventJson]}';
    } else if (isFinanceReportRequest) {
      responseBody =
          '{"data":{"period":"this_month","from":"2026-09-01",'
          '"to":"2026-09-30","total_income":"0.00",'
          '"total_expenses":"0.00","profit":"0.00","events":[],'
          '"transactions":[],"pagination":{"page":1,"page_size":20,'
          '"total":0,"total_pages":0}},"meta":{}}';
    } else if (includeTestEvent && isFinancialsRequest) {
      responseBody =
          '{"data":{"event_id":42,"total_income":"0.00",'
          '"total_expenses":"0.00","profit":"0.00",'
          '"income":[],"expenses":[]}}';
    } else if (includeTestEvent && isEventDetailsRequest) {
      responseBody = '{"data":$_eventJson}';
    } else if (isUserListRequest) {
      responseBody = '{"data":[]}';
    } else if (options.path.endsWith('/events')) {
      responseBody = '{"data":[]}';
    } else {
      responseBody =
          '{"data":{"from":"2026-01-01","to":"2026-01-31",'
          '"event_count":0,"upcoming_count":0,"running_count":0,'
          '"completed_count":0,"total_income":"0","total_expenses":"0",'
          '"profit":"0","events":[]}}';
    }

    return ResponseBody.fromString(
      responseBody,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
