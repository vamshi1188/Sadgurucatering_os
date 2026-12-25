import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sadguru_catering/core/network/api_client.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';

import '../../support/fake_token_storage.dart';

void main() {
  late HttpServer server;
  late String baseUrl;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);

    server.listen((request) async {
      switch (request.uri.path) {
        case '/success':
          request.response.headers.contentType = ContentType.json;
          request.response.statusCode = HttpStatus.ok;
          request.response.write(
            '{"data":{"status":"ok"},"meta":{"request_id":"req_123"}}',
          );

        case '/redirect':
          request.response.statusCode = HttpStatus.found;
          request.response.headers.set(HttpHeaders.locationHeader, '/success');

        case '/created':
          request.response.headers.contentType = ContentType.json;
          request.response.statusCode = HttpStatus.created;
          request.response.write('{"data":{"created":true}}');

        case '/updated':
          request.response.headers.contentType = ContentType.json;
          request.response.statusCode = HttpStatus.ok;
          request.response.write('{"data":{"updated":true}}');

        case '/put':
          request.response.headers.contentType = ContentType.json;
          if (request.method == 'PUT') {
            request.response.statusCode = HttpStatus.ok;
            request.response.write('{"data":{"updated":true}}');
          } else {
            request.response.statusCode = HttpStatus.methodNotAllowed;
          }

        case '/error':
          request.response.headers.contentType = ContentType.json;
          request.response.statusCode = HttpStatus.unauthorized;
          request.response.write(
            '{"error":{"code":"UNAUTHORIZED","message":"Authentication required"}}',
          );

        case '/forbidden':
          request.response.headers.contentType = ContentType.json;
          request.response.statusCode = HttpStatus.forbidden;
          request.response.write(
            '{"error":{"code":"FORBIDDEN","message":"Access denied"}}',
          );

        case '/not-found':
          request.response.headers.contentType = ContentType.json;
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(
            '{"error":{"code":"NOT_FOUND","message":"Resource not found"}}',
          );

        case '/server-error':
          request.response.headers.contentType = ContentType.json;
          request.response.statusCode = HttpStatus.internalServerError;
          request.response.write(
            '{"error":{"code":"SERVER_ERROR","message":"Server failure"}}',
          );

        case '/invalid':
          request.response.headers.contentType = ContentType.json;
          request.response.statusCode = HttpStatus.ok;
          request.response.write('{"unexpected":true}');

        case '/set-cookie':
          request.response.headers.contentType = ContentType.json;
          request.response.headers.add(
            'set-cookie',
            'sadguru_session=test-session; Path=/',
          );
          request.response.statusCode = HttpStatus.ok;
          request.response.write('{"data":{"authenticated":true}}');

        case '/check-cookie':
          request.response.headers.contentType = ContentType.json;
          final cookie = request.headers.value('cookie') ?? '';

          if (cookie.contains('sadguru_session=test-session')) {
            request.response.statusCode = HttpStatus.ok;
            request.response.write('{"data":{"cookie_received":true}}');
          } else {
            request.response.statusCode = HttpStatus.unauthorized;
            request.response.write(
              '{"error":{"code":"UNAUTHORIZED","message":"Cookie missing"}}',
            );
          }

        case '/check-auth':
          request.response.headers.contentType = ContentType.json;
          if (request.headers.value('authorization') ==
              'Bearer secure-session-token') {
            request.response.statusCode = HttpStatus.ok;
            request.response.write('{"data":{"authenticated":true}}');
          } else {
            request.response.statusCode = HttpStatus.unauthorized;
            request.response.write(
              '{"error":{"code":"UNAUTHORIZED","message":"Token missing"}}',
            );
          }

        default:
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(
            '{"error":{"code":"NOT_FOUND","message":"Resource not found"}}',
          );
      }

      await request.response.close();
    });

    baseUrl = 'http://${server.address.host}:${server.port}';
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('GET parses data and request ID', () async {
    final client = ApiClient(baseUrl: baseUrl);

    final response = await client.get<Map<String, dynamic>>(
      '/success',
      parser: (data) => Map<String, dynamic>.from(data as Map),
    );

    expect(response.data['status'], 'ok');
    expect(response.requestId, 'req_123');
  });

  test('does not follow automatic redirects', () async {
    final client = ApiClient(baseUrl: baseUrl);
    await expectLater(
      client.get<dynamic>('/redirect'),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 302),
      ),
    );
  });

  test('POST parses created response', () async {
    final client = ApiClient(baseUrl: baseUrl);

    final response = await client.post<Map<String, dynamic>>(
      '/created',
      data: {'name': 'Test'},
      parser: (data) => Map<String, dynamic>.from(data as Map),
    );

    expect(response.data['created'], true);
  });

  test('PUT parses updated response', () async {
    final client = ApiClient(baseUrl: baseUrl);

    final response = await client.put<Map<String, dynamic>>(
      '/put',
      data: {'name': 'Updated'},
      parser: (data) => Map<String, dynamic>.from(data as Map),
    );

    expect(response.data['updated'], true);
  });

  test('PATCH parses updated response', () async {
    final client = ApiClient(baseUrl: baseUrl);

    final response = await client.patch<Map<String, dynamic>>(
      '/updated',
      data: {'status': 'running'},
      parser: (data) => Map<String, dynamic>.from(data as Map),
    );

    expect(response.data['updated'], true);
  });

  test('parses backend error envelope', () async {
    final client = ApiClient(baseUrl: baseUrl);

    expect(
      () => client.get<dynamic>('/error'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'UNAUTHORIZED')
            .having((e) => e.message, 'message', 'Authentication required')
            .having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
  });

  test('rejects invalid success response', () async {
    final client = ApiClient(baseUrl: baseUrl);

    expect(
      () => client.get<dynamic>('/invalid'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Invalid server response',
        ),
      ),
    );
  });

  test('connection failure becomes ApiException', () async {
    await server.close(force: true);
    final client = ApiClient(baseUrl: baseUrl);

    expect(
      () => client.get<dynamic>('/success'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Unable to connect to the server',
        ),
      ),
    );
  });

  test('connection timeout becomes ApiException', () async {
    final client = _clientWithDioException(DioExceptionType.connectionTimeout);

    expect(
      () => client.get<dynamic>('/success'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'The request timed out',
        ),
      ),
    );
  });

  test('receive timeout becomes ApiException', () async {
    final client = _clientWithDioException(DioExceptionType.receiveTimeout);

    expect(
      () => client.get<dynamic>('/success'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'The request timed out',
        ),
      ),
    );
  });

  test('preserves API error details for common HTTP failures', () async {
    final client = ApiClient(baseUrl: baseUrl);

    final cases = <String, List<Object>>{
      '/error': [
        HttpStatus.unauthorized,
        'UNAUTHORIZED',
        'Authentication required',
      ],
      '/forbidden': [HttpStatus.forbidden, 'FORBIDDEN', 'Access denied'],
      '/not-found': [HttpStatus.notFound, 'NOT_FOUND', 'Resource not found'],
      '/server-error': [
        HttpStatus.internalServerError,
        'SERVER_ERROR',
        'Server failure',
      ],
    };

    for (final entry in cases.entries) {
      expect(
        () => client.get<dynamic>(entry.key),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', entry.value[0])
              .having((e) => e.code, 'code', entry.value[1])
              .having((e) => e.message, 'message', entry.value[2]),
        ),
      );
    }
  });

  test('a delayed 401 cannot sign out a new session', () async {
    final storage = FakeTokenStorage()..token = 'first';
    final dio = Dio(BaseOptions(baseUrl: baseUrl));
    dio.interceptors.add(
      InterceptorsWrapper(
        onError: (error, handler) {
          storage.token = 'replacement';
          handler.next(error);
        },
      ),
    );
    var expired = false;
    final client = ApiClient(baseUrl: baseUrl, dio: dio, secureStorage: storage)
      ..onUnauthorized = () {
        expired = true;
      };
    await expectLater(
      client.get<dynamic>('/error'),
      throwsA(isA<ApiException>()),
    );
    expect(storage.token, 'replacement');
    expect(expired, isFalse);
  });

  test('sends bearer token from secure storage', () async {
    final storage = FakeTokenStorage()..token = 'secure-session-token';
    final client = ApiClient(baseUrl: baseUrl, secureStorage: storage);

    final response = await client.get<Map<String, dynamic>>(
      '/check-auth',
      parser: (data) => Map<String, dynamic>.from(data as Map),
    );

    expect(response.data['authenticated'], true);
  });
}

ApiClient _clientWithDioException(DioExceptionType type) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test.invalid'));
  dio.httpClientAdapter = _ThrowingAdapter(type);
  return ApiClient(baseUrl: 'http://test.invalid', dio: dio);
}

class _ThrowingAdapter implements HttpClientAdapter {
  _ThrowingAdapter(this.type);

  final DioExceptionType type;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException(requestOptions: options, type: type);
  }

  @override
  void close({bool force = false}) {}
}
