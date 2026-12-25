import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/network/api_client.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/core/network/finance_recovery.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const id = '10000000-0000-4000-8000-000000000001';
  FinanceIntent make({
    String amount = '500.00',
    String path = '/events/1/income',
  }) => FinanceIntent(path, {
    'request_id': id,
    'description': 'Advance',
    'amount': amount,
  });
  FinanceRecovery recovery({
    int user = 1,
    String env = 'qa',
    bool Function()? active,
    Future<void> Function()? flush,
  }) => FinanceRecovery(
    environment: env,
    userId: user,
    isCurrent: active ?? () => true,
    flush: flush ?? () async {},
  );
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'a lost response persists the exact intent and blocks a new write',
    () async {
      final a = recovery();
      await a.restore();
      final original = make();
      await expectLater(
        a.record(original, (_, _) async {
          throw const ApiException(message: 'The request timed out');
        }),
        throwsA(isA<ApiException>()),
      );
      expect(a.pending?.encoded, original.encoded);
      a.dispose();
      final b = recovery();
      await b.restore();
      expect(b.pending?.encoded, original.encoded);
      var sent = 0;
      await expectLater(
        b.record(make(amount: '600.00'), (_, _) async {
          sent++;
          return 1;
        }),
        throwsA(isA<ApiException>()),
      );
      expect(sent, 0);
      expect(
        await b.record(b.pending!, (intent, guard) async {
          expect(intent.requestId, id);
          expect(intent.body['amount'], '500.00');
          expect(guard(), isTrue);
          sent++;
          return 9;
        }),
        9,
      );
      expect(sent, 1);
      expect(b.pending, isNull);
      b.dispose();
      final c = recovery();
      await c.restore();
      expect(c.pending, isNull);
      c.dispose();
    },
  );

  test('pending data is isolated by owner and API environment', () async {
    final a = recovery();
    await a.restore();
    await expectLater(
      a.record(make(), (_, _) async {
        throw const ApiException(message: 'Lost response');
      }),
      throwsA(isA<ApiException>()),
    );
    for (final b in [recovery(user: 2), recovery(env: 'production')]) {
      await b.restore();
      expect(b.pending, isNull);
      b.dispose();
    }
    expect(a.pending, isNotNull);
    a.dispose();
  });

  test(
    'first definite rejection clears; rejection after uncertainty does not',
    () async {
      const rejection = ApiException(
        message: 'Invalid',
        code: 'INVALID_REQUEST',
        statusCode: 400,
      );
      final a = recovery();
      await a.restore();
      await expectLater(
        a.record(make(), (_, _) async {
          throw rejection;
        }),
        throwsA(isA<ApiException>()),
      );
      expect(a.pending, isNull);
      await expectLater(
        a.record(make(), (_, _) async {
          throw const ApiException(message: 'Timeout');
        }),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        a.record(a.pending!, (_, _) async {
          throw rejection;
        }),
        throwsA(isA<ApiException>()),
      );
      expect(a.pending, isNotNull);
      a.dispose();
    },
  );

  test('storage flush failure and expired sessions never send', () async {
    var current = true;
    final a = recovery(
      active: () => current,
      flush: () async {
        throw StateError('disk');
      },
    );
    await a.restore();
    var sent = 0;
    await expectLater(
      a.record(make(), (_, _) async {
        sent++;
      }),
      throwsA(isA<ApiException>()),
    );
    expect(sent, 0);
    current = false;
    await expectLater(
      a.record(make(), (_, _) async {
        sent++;
      }),
      throwsA(isA<ApiException>()),
    );
    expect(sent, 0);
    a.dispose();
  });

  test(
    'API client replays the stored body and refuses a different request',
    () async {
      final bodies = <Map<String, dynamic>>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://test.invalid'));
      dio.httpClientAdapter = _RecoveryHttpAdapter(bodies);
      addTearDown(() => dio.close(force: true));
      final a = recovery();
      await a.restore();
      final api = ApiClient(baseUrl: 'http://test.invalid', dio: dio)
        ..financeRecovery = a;
      final original = make();
      await expectLater(
        api.post<dynamic>(original.path, data: original.body),
        throwsA(isA<ApiException>()),
      );
      expect(bodies, hasLength(1));
      a.dispose();
      final b = recovery();
      await b.restore();
      api.financeRecovery = b;
      await expectLater(
        api.post<dynamic>(original.path, data: make(amount: '700.00').body),
        throwsA(isA<ApiException>()),
      );
      expect(bodies, hasLength(1));
      final result = await api.post<dynamic>(
        b.pending!.path,
        data: b.pending!.body,
      );
      expect(result.data['id'], 42);
      expect(bodies, hasLength(2));
      expect(bodies[0], bodies[1]);
      expect(b.pending, isNull);
      b.dispose();
    },
  );

  test(
    'only supported idempotent paths and nonzero request IDs are stored',
    () {
      expect(FinanceIntent.protects('/owners/settlements'), isTrue);
      expect(FinanceIntent.protects('/owners/reversals'), isTrue);
      expect(FinanceIntent.protects('/owners/expenses'), isTrue);
      expect(FinanceIntent.protects('/events/2/income'), isTrue);
      expect(FinanceIntent.protects('/events/2/income/4'), isFalse);
      expect(FinanceIntent.protects('/auth/login'), isFalse);
      expect(() => make(path: '/auth/login'), throwsFormatException);
      expect(
        () => FinanceIntent('/owners/expenses', {
          'request_id': '00000000-0000-0000-0000-000000000000',
        }),
        throwsFormatException,
      );
    },
  );
}

class _RecoveryHttpAdapter implements HttpClientAdapter {
  _RecoveryHttpAdapter(this.bodies);

  final List<Map<String, dynamic>> bodies;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    expect(options.method, 'POST');
    expect(options.path, '/events/1/income');

    final body = await utf8.decoder.bind(requestStream!).join();
    bodies.add(jsonDecode(body) as Map<String, dynamic>);

    final first = bodies.length == 1;

    return ResponseBody.fromString(
      first
          ? '{"error":{"code":"INTERNAL_ERROR","message":"Unavailable"}}'
          : '{"data":{"id":42}}',
      first ? 503 : 201,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
