import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/network/api_client.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/features/workers/models/worker.dart';
import 'package:sadguru_catering/features/workers/services/worker_service.dart';

import '../../support/fake_token_storage.dart';
import 'worker_test.dart' as fixtures;

const _requestId = '550e8400-e29b-41d4-a716-446655440000';

/// Simulates backend HTTP responses without a live server.
class _WorkerResponseAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  int statusCode = 200;
  Object? responseBody;

  void respondWith(Object? data, {int status = 200}) {
    statusCode = status;
    responseBody = {'data': data};
  }

  void respondWithError({
    required int status,
    required String code,
    required String message,
  }) {
    statusCode = status;

    responseBody = {
      'error': {'code': code, 'message': message},
    };
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);

    return ResponseBody.fromString(
      jsonEncode(responseBody),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Verifies the HTTP method and endpoint.
RequestOptions _expectRequest(
  _WorkerResponseAdapter adapter,
  String method,
  String path,
) {
  expect(adapter.requests, hasLength(1));

  final request = adapter.requests.single;

  expect(request.method, method);
  expect(request.path, path);

  return request;
}

/// Returns the request body regardless of whether Dio
/// has already encoded it as a JSON string.
Map<String, dynamic> _requestPayload(RequestOptions request) {
  final data = request.data;

  if (data is String) {
    return Map<String, dynamic>.from(jsonDecode(data) as Map);
  }

  return Map<String, dynamic>.from(data as Map);
}

void main() {
  late Dio dio;
  late ApiClient apiClient;
  late WorkerService service;
  late FakeTokenStorage tokenStorage;
  late _WorkerResponseAdapter adapter;

  setUp(() {
    adapter = _WorkerResponseAdapter();

    tokenStorage = FakeTokenStorage()..token = 'test-owner-token';

    dio = Dio(
      BaseOptions(
        baseUrl: 'http://test.invalid/api/v1',
        headers: {
          Headers.contentTypeHeader: Headers.jsonContentType,
          Headers.acceptHeader: Headers.jsonContentType,
        },
      ),
    );

    dio.httpClientAdapter = adapter;

    apiClient = ApiClient(
      baseUrl: 'http://test.invalid/api/v1',
      dio: dio,
      secureStorage: tokenStorage,
    );

    service = WorkerService(apiClient);
  });

  tearDown(() {
    dio.close(force: true);
  });

  group('Worker directory API', () {
    test('getWorkers sends search and active filters', () async {
      adapter.respondWith([fixtures.workerJson()]);

      final workers = await service.getWorkers(
        search: ' Ramesh ',
        activeOnly: true,
      );

      final request = _expectRequest(adapter, 'GET', '/workers');

      expect(request.queryParameters, {
        'search': 'Ramesh',
        'active_only': 'true',
      });

      expect(workers, hasLength(1));
      expect(workers.single.id, 1);
      expect(workers.single.name, 'Ramesh');
      expect(workers.single.active, isTrue);
    });

    test('getWorkers supports an empty worker list', () async {
      adapter.respondWith([]);

      final workers = await service.getWorkers();

      final request = _expectRequest(adapter, 'GET', '/workers');

      expect(request.queryParameters, {'active_only': 'false'});

      expect(workers, isEmpty);
    });

    test('getWorkers returns an immutable list', () async {
      adapter.respondWith([fixtures.workerJson()]);

      final workers = await service.getWorkers();

      expect(() => workers.clear(), throwsUnsupportedError);
    });

    test('getWorker retrieves an individual profile', () async {
      adapter.respondWith(fixtures.workerJson());

      final worker = await service.getWorker(1);

      _expectRequest(adapter, 'GET', '/workers/1');

      expect(worker.id, 1);
      expect(worker.name, 'Ramesh');
      expect(worker.defaultRole, 'Cook');
    });

    test('createWorker sends normalized fields', () async {
      adapter.respondWith(fixtures.workerJson(), status: 201);

      final worker = await service.createWorker(
        name: ' Ramesh ',
        phone: ' 9876543210 ',
        defaultRole: ' Cook ',
      );

      final request = _expectRequest(adapter, 'POST', '/workers');

      expect(_requestPayload(request), {
        'name': 'Ramesh',
        'phone': '9876543210',
        'default_role': 'Cook',
      });

      expect(worker.id, 1);
      expect(worker.name, 'Ramesh');
    });

    test('createWorker converts blank optional fields to null', () async {
      final json = fixtures.workerJson()
        ..['phone'] = null
        ..['default_role'] = null;

      adapter.respondWith(json, status: 201);

      final worker = await service.createWorker(
        name: 'Ramesh',
        phone: '   ',
        defaultRole: '',
      );

      final request = _expectRequest(adapter, 'POST', '/workers');

      expect(_requestPayload(request), {
        'name': 'Ramesh',
        'phone': null,
        'default_role': null,
      });

      expect(worker.phone, isNull);
      expect(worker.defaultRole, isNull);
    });

    test('updateWorker uses PUT and sends complete fields', () async {
      final json = fixtures.workerJson()
        ..['name'] = 'Ramesh Kumar'
        ..['phone'] = null
        ..['default_role'] = 'Head Cook'
        ..['active'] = false;

      adapter.respondWith(json);

      final worker = await service.updateWorker(
        workerId: 1,
        name: ' Ramesh Kumar ',
        active: false,
        phone: null,
        defaultRole: ' Head Cook ',
      );

      final request = _expectRequest(adapter, 'PUT', '/workers/1');

      expect(_requestPayload(request), {
        'name': 'Ramesh Kumar',
        'phone': null,
        'default_role': 'Head Cook',
        'active': false,
      });

      expect(worker.name, 'Ramesh Kumar');
      expect(worker.active, isFalse);
    });

    test('setWorkerActive uses PATCH', () async {
      final json = fixtures.workerJson()..['active'] = false;

      adapter.respondWith(json);

      final worker = await service.setWorkerActive(workerId: 1, active: false);

      final request = _expectRequest(adapter, 'PATCH', '/workers/1/active');

      expect(_requestPayload(request), {'active': false});

      expect(worker.active, isFalse);
    });
  });

  group('Event worker API', () {
    test('getEventWorkers parses consolidated wage totals', () async {
      adapter.respondWith(fixtures.workerSummaryJson());

      final summary = await service.getEventWorkers(12);

      _expectRequest(adapter, 'GET', '/events/12/workers');

      expect(summary.eventId, 12);
      expect(summary.totalWorkers, 1);
      expect(summary.totalEarnedWages, '1500.00');
      expect(summary.totalPaid, '500.00');
      expect(summary.totalPending, '1000.00');
      expect(summary.workers, hasLength(1));

      expect(summary.workers.single.paymentStatus, WorkerPaymentStatus.partial);
    });

    test('getEventWorkers parses empty summaries', () async {
      adapter.respondWith(EventWorkerSummary.empty(12).toJson());

      final summary = await service.getEventWorkers(12);

      expect(summary.eventId, 12);
      expect(summary.totalWorkers, 0);
      expect(summary.workers, isEmpty);
      expect(summary.totalPaid, '0.00');
      expect(summary.totalPending, '0.00');
    });

    test('assignWorker sends the correct event payload', () async {
      adapter.respondWith(
        fixtures.eventWorkerJson(
          earnedWage: null,
          paidAmount: '0.00',
          pendingAmount: null,
          paymentStatus: 'not_confirmed',
        ),
        status: 201,
      );

      final worker = await service.assignWorker(
        eventId: 12,
        workerId: 1,
        workRole: ' Cook ',
        agreedWage: ' 1500.00 ',
        notes: ' Wedding catering ',
      );

      final request = _expectRequest(adapter, 'POST', '/events/12/workers');

      expect(_requestPayload(request), {
        'worker_id': 1,
        'work_role': 'Cook',
        'agreed_wage': '1500.00',
        'notes': 'Wedding catering',
      });

      expect(worker.id, 10);
      expect(worker.workerId, 1);
      expect(worker.earnedWage, isNull);

      expect(worker.paymentStatus, WorkerPaymentStatus.notConfirmed);
    });

    test('getEventWorker retrieves assignment details', () async {
      adapter.respondWith(fixtures.eventWorkerJson());

      final assignment = await service.getEventWorker(10);

      _expectRequest(adapter, 'GET', '/event-workers/10');

      expect(assignment.id, 10);
      expect(assignment.eventId, 12);
      expect(assignment.workerName, 'Ramesh');
      expect(assignment.pendingAmount, '1000.00');
    });

    test('updateEventWorker confirms earned wages with PUT', () async {
      adapter.respondWith(
        fixtures.eventWorkerJson(
          earnedWage: '1500.00',
          paidAmount: '0.00',
          pendingAmount: '1500.00',
          paymentStatus: 'unpaid',
        ),
      );

      final assignment = await service.updateEventWorker(
        assignmentId: 10,
        workRole: ' Cook ',
        agreedWage: '1500.00',
        earnedWage: ' 1500.00 ',
        notes: 'Wedding catering',
      );

      final request = _expectRequest(adapter, 'PUT', '/event-workers/10');

      expect(_requestPayload(request), {
        'work_role': 'Cook',
        'agreed_wage': '1500.00',
        'earned_wage': '1500.00',
        'notes': 'Wedding catering',
      });

      expect(assignment.isWageConfirmed, isTrue);

      expect(assignment.paymentStatus, WorkerPaymentStatus.unpaid);
    });

    test(
      'updateEventWorker sends explicit null for unconfirmed wages',
      () async {
        adapter.respondWith(
          fixtures.eventWorkerJson(
            earnedWage: null,
            paidAmount: '0.00',
            pendingAmount: null,
            paymentStatus: 'not_confirmed',
          ),
        );

        final assignment = await service.updateEventWorker(
          assignmentId: 10,
          workRole: 'Cook',
          agreedWage: '1500.00',
          earnedWage: null,
        );

        final request = _expectRequest(adapter, 'PUT', '/event-workers/10');

        final payload = _requestPayload(request);

        expect(payload.containsKey('earned_wage'), isTrue);

        expect(payload['earned_wage'], isNull);
        expect(payload['notes'], isNull);
        expect(assignment.isWageConfirmed, isFalse);
      },
    );
  });

  group('Worker payment API', () {
    test('getPayments retrieves payment history', () async {
      adapter.respondWith([fixtures.workerPaymentJson()]);

      final payments = await service.getPayments(10);

      _expectRequest(adapter, 'GET', '/event-workers/10/payments');

      expect(payments, hasLength(1));
      expect(payments.single.id, 20);
      expect(payments.single.amount, '500.00');
      expect(payments.single.paymentDate, '2026-12-18');

      expect(payments.single.paymentMethod, WorkerPaymentMethod.upi);
    });

    test('getPayments accepts empty payment history', () async {
      adapter.respondWith([]);

      final payments = await service.getPayments(10);

      expect(payments, isEmpty);
    });

    test('recordPayment sends the complete payment payload', () async {
      adapter.respondWith(fixtures.workerPaymentJson(), status: 201);

      final payment = await service.recordPayment(
        assignmentId: 10,
        amount: ' 500.00 ',
        paymentDate: ' 2026-12-18 ',
        paymentMethod: WorkerPaymentMethod.upi,
        requestId: _requestId.toUpperCase(),
        paymentReference: ' TEST123 ',
      );

      final request = _expectRequest(
        adapter,
        'POST',
        '/event-workers/10/payments',
      );

      final payload = _requestPayload(request);

      expect(payload, {
        'amount': '500.00',
        'payment_date': '2026-12-18',
        'payment_method': 'upi',
        'request_id': _requestId,
        'payment_reference': 'TEST123',
      });

      // Payment identity must come from the backend.
      expect(payload.containsKey('recorded_by'), isFalse);

      expect(payload.containsKey('event_worker_id'), isFalse);

      expect(payment.id, 20);
      expect(payment.amount, '500.00');
      expect(payment.recordedBy, 1);
      expect(payment.requestId, _requestId);
    });

    test('recordPayment preserves the request ID on retry', () async {
      adapter.respondWith(fixtures.workerPaymentJson(), status: 201);

      Future<WorkerPayment> submitPayment() {
        return service.recordPayment(
          assignmentId: 10,
          amount: '500.00',
          paymentDate: '2026-12-18',
          paymentMethod: WorkerPaymentMethod.upi,
          requestId: _requestId,
          paymentReference: 'TEST123',
        );
      }

      final first = await submitPayment();
      final retry = await submitPayment();

      expect(adapter.requests, hasLength(2));

      final firstPayload = _requestPayload(adapter.requests[0]);

      final retryPayload = _requestPayload(adapter.requests[1]);

      expect(firstPayload, retryPayload);

      expect(retryPayload['request_id'], _requestId);

      expect(first.id, retry.id);
    });

    test('recordPayment accepts a null payment reference', () async {
      final json = fixtures.workerPaymentJson()..['payment_reference'] = null;

      adapter.respondWith(json, status: 201);

      final payment = await service.recordPayment(
        assignmentId: 10,
        amount: '500.00',
        paymentDate: '2026-12-18',
        paymentMethod: WorkerPaymentMethod.upi,
        requestId: _requestId,
        paymentReference: '   ',
      );

      final payload = _requestPayload(adapter.requests.single);

      expect(payload['payment_reference'], isNull);
      expect(payment.paymentReference, isNull);
    });
  });

  group('Worker API authentication and errors', () {
    test('includes the existing bearer token', () async {
      adapter.respondWith([]);

      await service.getWorkers();

      expect(
        adapter.requests.single.headers['Authorization'],
        'Bearer test-owner-token',
      );
    });

    test('unauthorized response clears the session token', () async {
      adapter.respondWithError(
        status: 401,
        code: 'UNAUTHORIZED',
        message: 'Authentication required',
      );

      var unauthorizedCalled = false;

      apiClient.onUnauthorized = () {
        unauthorizedCalled = true;
      };

      await expectLater(
        service.getWorkers(),
        throwsA(
          isA<ApiException>()
              .having((error) => error.code, 'code', 'UNAUTHORIZED')
              .having((error) => error.statusCode, 'statusCode', 401),
        ),
      );

      expect(tokenStorage.token, isNull);
      expect(unauthorizedCalled, isTrue);
    });

    test('forbidden response preserves the session token', () async {
      adapter.respondWithError(
        status: 403,
        code: 'FORBIDDEN',
        message: 'Owner role required',
      );

      await expectLater(
        service.createWorker(name: 'Ramesh'),
        throwsA(
          isA<ApiException>()
              .having((error) => error.code, 'code', 'FORBIDDEN')
              .having((error) => error.statusCode, 'statusCode', 403),
        ),
      );

      expect(tokenStorage.token, 'test-owner-token');
    });

    test('maps worker not found errors', () async {
      adapter.respondWithError(
        status: 404,
        code: 'NOT_FOUND',
        message: 'Worker not found',
      );

      await expectLater(
        service.getWorker(999),
        throwsA(
          isA<ApiException>()
              .having((error) => error.code, 'code', 'NOT_FOUND')
              .having((error) => error.message, 'message', 'Worker not found')
              .having((error) => error.statusCode, 'statusCode', 404),
        ),
      );
    });

    test('maps duplicate assignment conflicts', () async {
      adapter.respondWithError(
        status: 409,
        code: 'CONFLICT',
        message: 'Worker already assigned',
      );

      await expectLater(
        service.assignWorker(
          eventId: 12,
          workerId: 1,
          workRole: 'Cook',
          agreedWage: '1500.00',
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.statusCode,
            'statusCode',
            409,
          ),
        ),
      );
    });

    test('maps payment conflicts without automatic retry', () async {
      adapter.respondWithError(
        status: 409,
        code: 'CONFLICT',
        message: 'Payment exceeds outstanding wages',
      );

      await expectLater(
        service.recordPayment(
          assignmentId: 10,
          amount: '2000.00',
          paymentDate: '2026-12-18',
          paymentMethod: WorkerPaymentMethod.cash,
          requestId: _requestId,
        ),
        throwsA(
          isA<ApiException>()
              .having((error) => error.statusCode, 'statusCode', 409)
              .having((error) => error.code, 'code', 'CONFLICT'),
        ),
      );

      expect(adapter.requests, hasLength(1));
    });

    test('rejects an invalid response envelope', () async {
      adapter.responseBody = {'unexpected': true};

      await expectLater(service.getWorker(1), throwsA(isA<ApiException>()));
    });

    test('rejects invalid worker object responses', () async {
      adapter.respondWith('invalid');

      await expectLater(service.getWorker(1), throwsA(isA<ApiException>()));
    });

    test('rejects invalid worker list responses', () async {
      adapter.respondWith({'invalid': true});

      await expectLater(service.getWorkers(), throwsA(isA<ApiException>()));
    });

    test('rejects malformed worker list items', () async {
      adapter.respondWith(['invalid worker']);

      await expectLater(service.getWorkers(), throwsA(isA<ApiException>()));
    });

    test('rejects unsupported backend payment status', () async {
      adapter.respondWith(fixtures.eventWorkerJson(paymentStatus: 'unknown'));

      await expectLater(
        service.getEventWorker(10),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'Invalid server response',
          ),
        ),
      );
    });

    test('rejects invalid monetary field types', () async {
      final json = fixtures.workerPaymentJson()..['amount'] = 500.00;

      adapter.respondWith([json]);

      await expectLater(service.getPayments(10), throwsA(isA<ApiException>()));
    });
  });
}
