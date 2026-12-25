import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sadguru_catering/features/workers/controllers/payment_recovery.dart';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/errors/app_error.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/features/workers/controllers/worker_controller.dart';
import 'package:sadguru_catering/features/workers/controllers/event_worker_controller.dart';
import 'package:sadguru_catering/features/workers/models/worker.dart';
import 'package:sadguru_catering/features/workers/services/worker_service_contract.dart';

import 'worker_test.dart' as fixtures;

const _requestId = '550e8400-e29b-41d4-a716-446655440000';

class _FakeWorkerService implements WorkerServiceContract {
  @override
  Null get serving => null;
  @override
  Future<void> removeAssignment(int id) async {
    if (summary.workers.single.id == id) {
      summary = EventWorkerSummary.empty(summary.eventId);
    }
  }

  List<Worker> directory = [Worker.fromJson(fixtures.workerJson())];

  EventWorkerSummary summary = EventWorkerSummary.fromJson(
    fixtures.workerSummaryJson(),
  );

  List<WorkerPayment> payments = [];

  final List<Map<String, dynamic>> paymentRequests = [];

  ApiException? directoryError;
  ApiException? summaryError;
  ApiException? mutationError;
  ApiException? paymentError;

  Future<List<Worker>> Function(String, bool)? directoryLoader;

  Completer<WorkerPayment>? paymentCompleter;

  int directoryLoadCount = 0;
  int summaryLoadCount = 0;
  int createCount = 0;
  int updateCount = 0;
  int assignmentCount = 0;

  String? lastSearch;
  bool? lastActiveOnly;
  String? lastEarnedWage;

  @override
  Future<List<Worker>> getWorkers({
    String search = '',
    bool activeOnly = false,
  }) async {
    directoryLoadCount++;
    lastSearch = search;
    lastActiveOnly = activeOnly;

    if (directoryError != null) {
      throw directoryError!;
    }

    if (directoryLoader != null) {
      return directoryLoader!(search, activeOnly);
    }

    return directory.where((worker) {
      final matchesSearch = worker.name.toLowerCase().contains(
        search.toLowerCase(),
      );

      return matchesSearch && (!activeOnly || worker.active);
    }).toList();
  }

  @override
  Future<Worker> getWorker(int workerId) async {
    return directory.firstWhere((worker) => worker.id == workerId);
  }

  @override
  Future<Worker> createWorker({
    required String name,
    String? phone,
    String? address,
    String? defaultRole,
  }) async {
    createCount++;

    if (mutationError != null) {
      throw mutationError!;
    }

    final worker = Worker.fromJson({
      ...fixtures.workerJson(),
      'id': 2,
      'name': name,
      'phone': phone,
      'address': address,
      'default_role': defaultRole,
    });

    directory = [...directory, worker];

    return worker;
  }

  @override
  Future<Worker> updateWorker({
    required int workerId,
    required String name,
    required bool active,
    String? phone,
    String? address,
    String? defaultRole,
  }) async {
    updateCount++;

    if (mutationError != null) {
      throw mutationError!;
    }

    final worker = Worker.fromJson({
      ...fixtures.workerJson(),
      'id': workerId,
      'name': name,
      'phone': phone,
      'address': address,
      'default_role': defaultRole,
      'active': active,
    });

    directory = directory
        .map((item) => item.id == workerId ? worker : item)
        .toList();

    return worker;
  }

  @override
  Future<Worker> setWorkerActive({
    required int workerId,
    required bool active,
  }) async {
    final worker = await getWorker(workerId);

    return updateWorker(
      workerId: worker.id,
      name: worker.name,
      active: active,
      phone: worker.phone,
      defaultRole: worker.defaultRole,
    );
  }

  @override
  Future<EventWorkerSummary> getEventWorkers(int eventId) async {
    summaryLoadCount++;

    if (summaryError != null) {
      throw summaryError!;
    }

    return summary;
  }

  @override
  Future<EventWorker> assignWorker({
    required int eventId,
    required int workerId,
    required String workRole,
    required String agreedWage,
    String? notes,
  }) async {
    assignmentCount++;

    if (mutationError != null) {
      throw mutationError!;
    }

    final assignment = EventWorker.fromJson({
      ...fixtures.eventWorkerJson(
        earnedWage: null,
        paidAmount: '0.00',
        pendingAmount: null,
        paymentStatus: 'not_confirmed',
      ),
      'event_id': eventId,
      'worker_id': workerId,
      'work_role': workRole,
      'agreed_wage': agreedWage,
      'notes': notes,
    });

    summary = EventWorkerSummary.fromJson({
      ...EventWorkerSummary.empty(eventId).toJson(),
      'total_workers': 1,
      'total_agreed_wages': agreedWage,
      'unconfirmed_workers': 1,
      'workers': [assignment.toJson()],
    });

    return assignment;
  }

  @override
  Future<EventWorker> getEventWorker(int assignmentId) async {
    return summary.workers.firstWhere((worker) => worker.id == assignmentId);
  }

  @override
  Future<EventWorker> updateEventWorker({
    required int assignmentId,
    required String workRole,
    required String agreedWage,
    required String? earnedWage,
    String? notes,
  }) async {
    lastEarnedWage = earnedWage;

    if (mutationError != null) {
      throw mutationError!;
    }

    final existing = await getEventWorker(assignmentId);

    final assignment = EventWorker.fromJson({
      ...existing.toJson(),
      'work_role': workRole,
      'agreed_wage': agreedWage,
      'earned_wage': earnedWage,
      'paid_amount': '0.00',
      'pending_amount': earnedWage,
      'payment_status': earnedWage == null ? 'not_confirmed' : 'unpaid',
      'notes': notes,
    });

    summary = EventWorkerSummary.fromJson({
      ...summary.toJson(),
      'total_agreed_wages': agreedWage,
      'total_earned_wages': earnedWage ?? '0.00',
      'total_paid': '0.00',
      'total_pending': earnedWage ?? '0.00',
      'unconfirmed_workers': earnedWage == null ? 1 : 0,
      'unpaid_workers': earnedWage == null ? 0 : 1,
      'partially_paid_workers': 0,
      'fully_paid_workers': 0,
      'workers': [assignment.toJson()],
    });

    return assignment;
  }

  @override
  Future<List<WorkerPayment>> getPayments(
    int assignmentId, {
    bool serving = false,
    String? requestId,
  }) async {
    return payments
        .where((payment) => payment.eventWorkerId == assignmentId)
        .toList();
  }

  @override
  Future<WorkerPayment> recordPayment({
    required int assignmentId,
    required String amount,
    required String paymentDate,
    required WorkerPaymentMethod paymentMethod,
    required String requestId,
    String? paymentReference,
    String? payer,
    bool serving = false,
  }) async {
    paymentRequests.add({
      'assignment_id': assignmentId,
      'amount': amount,
      'payment_date': paymentDate,
      'payment_method': paymentMethod.value,
      'request_id': requestId,
      'payment_reference': paymentReference,
    });

    if (paymentError != null) {
      throw paymentError!;
    }

    if (paymentCompleter != null) {
      return paymentCompleter!.future;
    }

    final payment = WorkerPayment.fromJson({
      ...fixtures.workerPaymentJson(),
      'event_worker_id': assignmentId,
      'amount': amount,
      'payment_date': paymentDate,
      'payment_method': paymentMethod.value,
      'request_id': requestId,
      'payment_reference': paymentReference,
    });

    payments = [...payments, payment];

    return payment;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Durable worker payments', () {
    const channel = MethodChannel('sadguru/worker_payments');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late _FakeWorkerService service;
    late bool loggedIn;
    PaymentRecovery recovery({int owner = 1, String environment = 'test'}) =>
        PaymentRecovery(
          environment: environment,
          userId: owner,
          service: service,
          isCurrent: () => loggedIn,
        );
    const intent = PendingWorkerPayment(
      assignmentId: 10,
      amount: '500.00',
      paymentDate: '2026-12-18',
      paymentMethod: WorkerPaymentMethod.upi,
      requestId: _requestId,
      paymentReference: 'TEST123',
    );

    setUp(() {
      loggedIn = true;
      service = _FakeWorkerService();
      FlutterSecureStorage.setMockInitialValues({});
      messenger.setMockMethodCallHandler(channel, (call) async => true);
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('timeout survives logout and restart, only the owner and backend can retry', () async {
      final original = recovery();
      await original.restore();
      final c = EventWorkerController(
        eventId: 12,
        service: service,
        recovery: original,
        requestIdFactory: () => _requestId,
      );
      await c.load();
      service.paymentError = const ApiException(
        message: 'The request timed out',
      );
      await c.recordPayment(
        assignmentId: 10,
        amount: '500.00',
        paymentDate: '2026-12-18',
        paymentMethod: WorkerPaymentMethod.upi,
        paymentReference: 'TEST123',
      );
      expect(c.pendingPayment?.requestId, _requestId);
      c.dispose();
      original.dispose();
      for (final other in [
        recovery(owner: 2),
        recovery(environment: 'other'),
      ]) {
        await other.restore();
        expect(other.pending, isNull);
        await expectLater(
          other.record(intent, retry: true),
          throwsA(isA<ApiException>()),
        );
      }
      final restored = recovery();
      await restored.restore();
      expect(restored.pending!.encode(), intent.encode());
      expect(service.paymentRequests, hasLength(1));
      loggedIn = false;
      await expectLater(
        restored.record(intent, retry: true),
        throwsA(isA<ApiException>()),
      );
      loggedIn = true;
      service.paymentError = null;
      await restored.record(restored.pending!, retry: true);
      expect(service.paymentRequests, hasLength(2));
      expect(service.paymentRequests.first, service.paymentRequests.last);
      final after = recovery();
      await after.restore();
      expect(after.pending, isNull);
    });

    test(
      'restart reconciles committed UUID without repeating the request',
      () async {
        final first = recovery();
        await first.restore();
        service.paymentError = const ApiException(
          message: 'Expired',
          statusCode: 401,
        );
        await expectLater(
          first.record(intent, retry: false),
          throwsA(isA<ApiException>()),
        );
        service.payments = [
          WorkerPayment.fromJson(fixtures.workerPaymentJson()),
        ];
        final second = recovery();
        await second.restore();
        expect(second.pending, isNull);
        expect(second.failed, isFalse);
        expect(service.paymentRequests, hasLength(1));
      },
    );

    test('disk failure blocks POST and preserves the saved intent', () async {
      final first = recovery();
      await first.restore();
      messenger.setMockMethodCallHandler(channel, (call) async => false);
      await expectLater(
        first.record(intent, retry: false),
        throwsA(isA<ApiException>()),
      );
      expect(service.paymentRequests, isEmpty);
      expect(first.ready, isFalse);
      final after = recovery();
      await after.restore();
      expect(after.pending?.requestId, intent.requestId);
    });

    test(
      'unresolved slot blocks duplicate taps and conflicting history',
      () async {
        final first = recovery();
        await first.restore();
        service.paymentError = const ApiException(message: 'timeout');
        final attempt = first.record(intent, retry: false);
        final blocked = first.record(intent, retry: false);
        await Future.wait([
          expectLater(attempt, throwsA(isA<ApiException>())),
          expectLater(blocked, throwsA(isA<ApiException>())),
        ]);
        expect(service.paymentRequests, hasLength(1));
        service.payments = [
          WorkerPayment.fromJson({
            ...fixtures.workerPaymentJson(),
            'amount': '0.01',
          }),
        ];
        final next = recovery();
        await next.restore();
        expect(next.pending?.requestId, _requestId);
        expect(next.failed, isTrue);
        await expectLater(
          next.record(intent, retry: true),
          throwsA(isA<ApiException>()),
        );
        expect(service.paymentRequests, hasLength(1));
      },
    );

    test(
      'definitive rejection reconciles before allowing correction',
      () async {
        final first = recovery();
        await first.restore();
        service.paymentError = const ApiException(
          message: 'payment exceeds pending wages',
          statusCode: 409,
        );
        await expectLater(
          first.record(intent, retry: false),
          throwsA(isA<ApiException>()),
        );
        final next = recovery();
        await next.restore();
        expect(next.pending, isNull);
        expect(service.paymentRequests, hasLength(1));
      },
    );
  });
  late _FakeWorkerService service;

  setUp(() {
    service = _FakeWorkerService();
  });

  group('WorkerController', () {
    late WorkerController controller;

    setUp(() {
      controller = WorkerController(service);
    });

    tearDown(() {
      controller.dispose();
    });

    test('loads the worker directory', () async {
      await controller.load();

      expect(controller.workers, hasLength(1));
      expect(controller.workers.single.name, 'Ramesh');
      expect(controller.hasLoaded, isTrue);
      expect(controller.isLoading, isFalse);
      expect(controller.error, isNull);
    });

    test('searches and filters workers', () async {
      await controller.load(search: ' Ramesh ', activeOnly: true);

      expect(service.lastSearch, 'Ramesh');
      expect(service.lastActiveOnly, isTrue);
      expect(controller.workers, hasLength(1));

      await controller.searchWorkers('Unknown');

      expect(controller.workers, isEmpty);

      await controller.clearFilters();

      expect(controller.workers, hasLength(1));
      expect(controller.activeOnly, isFalse);
    });

    test('ignores outdated search responses', () async {
      final first = Completer<List<Worker>>();
      final second = Completer<List<Worker>>();

      service.directoryLoader = (search, activeOnly) {
        return search == 'first' ? first.future : second.future;
      };

      final oldRequest = controller.searchWorkers('first');
      final newRequest = controller.searchWorkers('second');

      second.complete([]);
      await newRequest;

      first.complete(service.directory);
      await oldRequest;

      expect(controller.search, 'second');
      expect(controller.workers, isEmpty);
      expect(controller.isLoading, isFalse);
    });

    test('creates and refreshes workers', () async {
      await controller.load();

      final worker = await controller.createWorker(
        name: 'Suresh',
        defaultRole: 'Helper',
      );

      expect(worker?.name, 'Suresh');
      expect(controller.workers, hasLength(2));
      expect(service.createCount, 1);
      expect(controller.isMutating, isFalse);
    });

    test('updates worker details', () async {
      await controller.load();

      final worker = await controller.updateWorker(
        workerId: 1,
        name: 'Ramesh Kumar',
        active: true,
      );

      expect(worker?.name, 'Ramesh Kumar');
      expect(controller.findWorker(1)?.name, 'Ramesh Kumar');
    });

    test('deactivates workers without deleting them', () async {
      await controller.load(activeOnly: true);

      final worker = await controller.setWorkerActive(
        workerId: 1,
        active: false,
      );

      expect(worker?.active, isFalse);
      expect(controller.workers, isEmpty);

      await controller.clearFilters();

      expect(controller.workers.single.active, isFalse);
    });

    test('maps network errors and recovers on retry', () async {
      service.directoryError = const ApiException(
        message: 'Unable to connect to the server',
      );

      await controller.load();

      expect(controller.error?.type, AppErrorType.network);
      expect(controller.isStale, isTrue);

      service.directoryError = null;

      await controller.retry();

      expect(controller.error, isNull);
      expect(controller.isStale, isFalse);
      expect(controller.workers, hasLength(1));
    });

    test('returns saved worker even when refresh fails', () async {
      await controller.load();

      service.directoryError = const ApiException(
        message: 'The request timed out',
      );

      final worker = await controller.createWorker(name: 'Suresh');

      expect(worker?.name, 'Suresh');
      expect(controller.isStale, isTrue);
      expect(controller.error, isNotNull);
      expect(service.createCount, 1);
    });

    test('handles forbidden mutations', () async {
      service.mutationError = const ApiException(
        message: 'Owner role required',
        statusCode: 403,
      );

      final worker = await controller.createWorker(name: 'Suresh');

      expect(worker, isNull);
      expect(controller.error?.type, AppErrorType.forbidden);
      expect(controller.isMutating, isFalse);
    });
  });

  group('EventWorkerController', () {
    late EventWorkerController controller;

    setUp(() {
      controller = EventWorkerController(
        eventId: 12,
        service: service,
        requestIdFactory: () => _requestId,
      );
    });

    tearDown(() {
      controller.dispose();
    });

    Future<WorkerPayment?> submitPayment() {
      return controller.recordPayment(
        assignmentId: 10,
        amount: '500.00',
        paymentDate: '2026-12-18',
        paymentMethod: WorkerPaymentMethod.upi,
        paymentReference: 'TEST123',
      );
    }

    test('loads authoritative wage totals', () async {
      await controller.load();

      expect(controller.totalWorkers, 1);
      expect(controller.totalEarnedWages, '1500.00');
      expect(controller.totalPaid, '500.00');
      expect(controller.totalPending, '1000.00');
      expect(controller.hasLoaded, isTrue);
      expect(controller.isWorkerAssigned(1), isTrue);
    });

    test('assigns a worker and refreshes totals', () async {
      service.summary = EventWorkerSummary.empty(12);

      await controller.load();

      final assignment = await controller.assignWorker(
        workerId: 1,
        workRole: 'Cook',
        agreedWage: '1500.00',
      );

      expect(assignment, isNotNull);
      expect(controller.totalWorkers, 1);
      expect(controller.totalAgreedWages, '1500.00');
      expect(controller.summary.unconfirmedWorkers, 1);
      expect(service.assignmentCount, 1);
    });

    test(
      'removal refreshes an unpaid assignment and preserves the profile',
      () async {
        service.summary = EventWorkerSummary.empty(12);
        await controller.load();
        final assignment = await controller.assignWorker(
          workerId: 1,
          workRole: 'Cook',
          agreedWage: '1250.00',
        );
        expect(await controller.removeAssignment(assignment!.id), isTrue);
        expect(controller.totalWorkers, 0);
        expect(controller.totalAgreedWages, '0.00');
        expect(controller.isWorkerAssigned(1), isFalse);
        expect(service.directory.single.id, 1);
      },
    );

    test(
      'removal cannot erase paid work or another event assignment',
      () async {
        await controller.load();
        expect(await controller.removeAssignment(10), isFalse);
        expect(await controller.removeAssignment(123), isFalse);
        expect(controller.totalPaid, '500.00');
      },
    );

    test('confirms wages and refreshes summary', () async {
      service.summary = EventWorkerSummary.empty(12);

      await controller.load();

      await controller.assignWorker(
        workerId: 1,
        workRole: 'Cook',
        agreedWage: '1500.00',
        notes: 'Wedding catering',
      );

      final result = await controller.confirmWages(
        assignmentId: 10,
        earnedWage: '1500.00',
      );

      expect(result?.isWageConfirmed, isTrue);
      expect(result?.notes, 'Wedding catering');
      expect(service.lastEarnedWage, '1500.00');
      expect(controller.totalPending, '1500.00');
      expect(controller.summary.unpaidWorkers, 1);
    });

    test('records payment and refreshes event summary', () async {
      await controller.load();

      service.summary = EventWorkerSummary.fromJson({
        ...fixtures.workerSummaryJson(),
        'total_paid': '1000.00',
        'total_pending': '500.00',
        'workers': [
          fixtures.eventWorkerJson(
            paidAmount: '1000.00',
            pendingAmount: '500.00',
          ),
        ],
      });

      final payment = await submitPayment();

      expect(payment?.amount, '500.00');
      expect(payment?.requestId, _requestId);
      expect(controller.totalPaid, '1000.00');
      expect(controller.totalPending, '500.00');
      expect(controller.hasPendingPayment, isFalse);
      expect(service.paymentRequests, hasLength(1));
    });

    test('preserves payment after timeout and retries safely', () async {
      await controller.load();

      service.paymentError = const ApiException(
        message: 'The request timed out',
      );

      final first = await submitPayment();

      expect(first, isNull);
      expect(controller.hasPendingPayment, isTrue);
      expect(controller.pendingPayment?.requestId, _requestId);
      expect(controller.error?.type, AppErrorType.timeout);

      // A different payment must not start.
      expect(await submitPayment(), isNull);
      expect(service.paymentRequests, hasLength(1));

      service.paymentError = null;

      final retry = await controller.retryPendingPayment();

      expect(retry, isNotNull);
      expect(service.paymentRequests, hasLength(2));

      expect(service.paymentRequests[0], service.paymentRequests[1]);

      expect(controller.hasPendingPayment, isFalse);
    });

    test('preserves unresolved payment after retry conflict', () async {
      await controller.load();

      service.paymentError = const ApiException(
        message: 'The request timed out',
      );

      await submitPayment();

      service.paymentError = const ApiException(
        message: 'Payment conflict',
        statusCode: 409,
      );

      final result = await controller.retryPendingPayment();

      expect(result, isNull);
      expect(controller.hasPendingPayment, isTrue);
      expect(controller.pendingPayment?.requestId, _requestId);
    });

    test('clears pending payment after initial rejection', () async {
      await controller.load();

      service.paymentError = const ApiException(
        message: 'Payment exceeds outstanding wages',
        statusCode: 409,
      );

      final result = await submitPayment();

      expect(result, isNull);
      expect(controller.hasPendingPayment, isFalse);
      expect(controller.error?.statusCode, 409);
      expect(controller.isStale, isTrue);
    });

    test('prevents simultaneous payment submissions', () async {
      await controller.load();

      final completer = Completer<WorkerPayment>();
      service.paymentCompleter = completer;

      final first = submitPayment();

      expect(controller.isMutating, isTrue);

      final second = await submitPayment();

      expect(second, isNull);
      expect(service.paymentRequests, hasLength(1));

      completer.complete(WorkerPayment.fromJson(fixtures.workerPaymentJson()));

      expect(await first, isNotNull);
      expect(controller.isMutating, isFalse);
    });

    test('does not repeat a saved payment when refresh fails', () async {
      await controller.load();

      service.summaryError = const ApiException(
        message: 'The request timed out',
      );

      final payment = await submitPayment();

      expect(payment, isNotNull);
      expect(controller.hasPendingPayment, isFalse);
      expect(controller.isStale, isTrue);

      expect(await submitPayment(), isNull);
      expect(service.paymentRequests, hasLength(1));
    });

    test('loads worker payment history', () async {
      await controller.load();

      service.payments = [WorkerPayment.fromJson(fixtures.workerPaymentJson())];

      final payments = await controller.loadPayments(10);

      expect(payments, hasLength(1));
      expect(controller.payments.single.amount, '500.00');
      expect(controller.paymentAssignmentId, 10);
      expect(controller.isLoadingPayments, isFalse);
    });

    test('rejects assignments outside the loaded event', () async {
      await controller.load();

      final result = await controller.recordPayment(
        assignmentId: 999,
        amount: '500.00',
        paymentDate: '2026-12-18',
        paymentMethod: WorkerPaymentMethod.cash,
      );

      expect(result, isNull);
      expect(service.paymentRequests, isEmpty);
    });
  });

  test('disposal during directory loading is safe', () async {
    final completer = Completer<List<Worker>>();

    service.directoryLoader = (_, _) => completer.future;

    final controller = WorkerController(service);

    final loading = controller.load();

    controller.dispose();

    completer.complete(service.directory);

    await expectLater(loading, completes);
  });
}
