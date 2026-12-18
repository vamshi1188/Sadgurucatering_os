import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/features/workers/models/worker.dart';

const testTimestamp = '2026-12-18T10:00:00Z';

Map<String, dynamic> workerJson() {
  return {
    'id': 1,
    'name': 'Ramesh',
    'phone': '9876543210',
    'default_role': 'Cook',
    'active': true,
    'created_at': testTimestamp,
    'updated_at': testTimestamp,
  };
}

Map<String, dynamic> eventWorkerJson({
  String? earnedWage = '1500.00',
  String paidAmount = '500.00',
  String? pendingAmount = '1000.00',
  String paymentStatus = 'partial',
}) {
  return {
    'id': 10,
    'event_id': 12,
    'worker_id': 1,
    'worker_name': 'Ramesh',
    'work_role': 'Cook',
    'agreed_wage': '1500.00',
    'earned_wage': earnedWage,
    'paid_amount': paidAmount,
    'pending_amount': pendingAmount,
    'payment_status': paymentStatus,
    'notes': 'Wedding catering',
    'created_at': testTimestamp,
    'updated_at': testTimestamp,
  };
}

Map<String, dynamic> workerPaymentJson() {
  return {
    'id': 20,
    'event_worker_id': 10,
    'amount': '500.00',
    'payment_date': '2026-12-18',
    'payment_method': 'upi',
    'payment_reference': 'TEST123',
    'request_id': '550e8400-e29b-41d4-a716-446655440000',
    'recorded_by': 1,
    'created_at': testTimestamp,
  };
}

Map<String, dynamic> workerSummaryJson() {
  return {
    'event_id': 12,
    'total_workers': 1,
    'total_agreed_wages': '1500.00',
    'total_earned_wages': '1500.00',
    'total_paid': '500.00',
    'total_pending': '1000.00',
    'unconfirmed_workers': 0,
    'unpaid_workers': 0,
    'partially_paid_workers': 1,
    'fully_paid_workers': 0,
    'workers': [eventWorkerJson()],
  };
}

void main() {
  group('Worker model', () {
    test('parses all backend fields', () {
      final worker = Worker.fromJson(workerJson());

      expect(worker.id, 1);
      expect(worker.name, 'Ramesh');
      expect(worker.phone, '9876543210');
      expect(worker.defaultRole, 'Cook');
      expect(worker.active, isTrue);

      expect(worker.createdAt, DateTime.parse(testTimestamp));

      expect(worker.updatedAt, DateTime.parse(testTimestamp));
    });

    test('accepts nullable phone and default role', () {
      final json = workerJson();

      json['phone'] = null;
      json['default_role'] = null;

      final worker = Worker.fromJson(json);

      expect(worker.phone, isNull);
      expect(worker.defaultRole, isNull);
    });

    test('preserves inactive worker status', () {
      final json = workerJson();
      json['active'] = false;

      final worker = Worker.fromJson(json);

      expect(worker.active, isFalse);
    });

    test('supports Telugu worker names', () {
      final json = workerJson();
      json['name'] = 'రమేష్';

      final worker = Worker.fromJson(json);

      expect(worker.name, 'రమేష్');
      expect(worker.toJson()['name'], 'రమేష్');
    });

    test('serializes and parses worker records', () {
      final original = Worker.fromJson(workerJson());

      final restored = Worker.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.name, original.name);
      expect(restored.phone, original.phone);
      expect(restored.defaultRole, original.defaultRole);
      expect(restored.active, original.active);
      expect(restored.createdAt, original.createdAt);
      expect(restored.updatedAt, original.updatedAt);
    });
  });

  group('WorkerPaymentStatus', () {
    test('maps backend status values', () {
      const expected = {
        'not_confirmed': WorkerPaymentStatus.notConfirmed,
        'unpaid': WorkerPaymentStatus.unpaid,
        'partial': WorkerPaymentStatus.partial,
        'paid': WorkerPaymentStatus.paid,
      };

      for (final entry in expected.entries) {
        expect(WorkerPaymentStatus.fromValue(entry.key), entry.value);

        expect(entry.value.value, entry.key);
      }
    });

    test('rejects unsupported statuses', () {
      expect(
        () => WorkerPaymentStatus.fromValue('unknown'),
        throwsFormatException,
      );
    });
  });

  group('WorkerPaymentMethod', () {
    test('maps supported payment methods', () {
      const expected = {
        'cash': WorkerPaymentMethod.cash,
        'upi': WorkerPaymentMethod.upi,
        'bank_transfer': WorkerPaymentMethod.bankTransfer,
        'other': WorkerPaymentMethod.other,
      };

      for (final entry in expected.entries) {
        expect(WorkerPaymentMethod.fromValue(entry.key), entry.value);

        expect(entry.value.value, entry.key);
      }
    });

    test('rejects unsupported payment methods', () {
      expect(
        () => WorkerPaymentMethod.fromValue('invalid'),
        throwsFormatException,
      );
    });
  });

  group('EventWorker model', () {
    test('parses all assignment fields', () {
      final worker = EventWorker.fromJson(eventWorkerJson());

      expect(worker.id, 10);
      expect(worker.eventId, 12);
      expect(worker.workerId, 1);
      expect(worker.workerName, 'Ramesh');
      expect(worker.workRole, 'Cook');
      expect(worker.agreedWage, '1500.00');
      expect(worker.earnedWage, '1500.00');
      expect(worker.paidAmount, '500.00');
      expect(worker.pendingAmount, '1000.00');

      expect(worker.paymentStatus, WorkerPaymentStatus.partial);

      expect(worker.notes, 'Wedding catering');

      expect(worker.createdAt, DateTime.parse(testTimestamp));

      expect(worker.updatedAt, DateTime.parse(testTimestamp));
    });

    test('handles unconfirmed wages', () {
      final worker = EventWorker.fromJson(
        eventWorkerJson(
          earnedWage: null,
          paidAmount: '0.00',
          pendingAmount: null,
          paymentStatus: 'not_confirmed',
        ),
      );

      expect(worker.earnedWage, isNull);
      expect(worker.pendingAmount, isNull);
      expect(worker.isWageConfirmed, isFalse);
      expect(worker.isFullyPaid, isFalse);
      expect(worker.hasPendingWages, isFalse);
      expect(worker.canRecordPayment, isFalse);
    });

    test('allows payment for confirmed unpaid wages', () {
      final worker = EventWorker.fromJson(
        eventWorkerJson(
          earnedWage: '1500.00',
          paidAmount: '0.00',
          pendingAmount: '1500.00',
          paymentStatus: 'unpaid',
        ),
      );

      expect(worker.isWageConfirmed, isTrue);
      expect(worker.isFullyPaid, isFalse);
      expect(worker.hasPendingWages, isTrue);
      expect(worker.canRecordPayment, isTrue);
    });

    test('allows payment for partially settled wages', () {
      final worker = EventWorker.fromJson(eventWorkerJson());

      expect(worker.isWageConfirmed, isTrue);
      expect(worker.isFullyPaid, isFalse);
      expect(worker.hasPendingWages, isTrue);
      expect(worker.canRecordPayment, isTrue);
    });

    test('disables payment for fully settled wages', () {
      final worker = EventWorker.fromJson(
        eventWorkerJson(
          earnedWage: '1500.00',
          paidAmount: '1500.00',
          pendingAmount: '0.00',
          paymentStatus: 'paid',
        ),
      );

      expect(worker.isWageConfirmed, isTrue);
      expect(worker.isFullyPaid, isTrue);
      expect(worker.hasPendingWages, isFalse);
      expect(worker.canRecordPayment, isFalse);
    });

    test('distinguishes zero wages from unconfirmed wages', () {
      final worker = EventWorker.fromJson(
        eventWorkerJson(
          earnedWage: '0.00',
          paidAmount: '0.00',
          pendingAmount: '0.00',
          paymentStatus: 'paid',
        ),
      );

      expect(worker.isWageConfirmed, isTrue);
      expect(worker.isFullyPaid, isTrue);
      expect(worker.canRecordPayment, isFalse);
    });

    test('preserves exact monetary values', () {
      final json = eventWorkerJson();

      json['agreed_wage'] = '9999999999.99';
      json['earned_wage'] = '9999999999.99';
      json['paid_amount'] = '0.01';
      json['pending_amount'] = '9999999999.98';

      final worker = EventWorker.fromJson(json);

      expect(worker.agreedWage, '9999999999.99');
      expect(worker.earnedWage, '9999999999.99');
      expect(worker.paidAmount, '0.01');
      expect(worker.pendingAmount, '9999999999.98');
    });

    test('preserves nullable notes', () {
      final json = eventWorkerJson();
      json['notes'] = null;

      final worker = EventWorker.fromJson(json);

      expect(worker.notes, isNull);
      expect(worker.toJson()['notes'], isNull);
    });

    test('serializes and parses event worker records', () {
      final original = EventWorker.fromJson(eventWorkerJson());

      final restored = EventWorker.fromJson(original.toJson());

      expect(restored.toJson(), original.toJson());
    });
  });

  group('WorkerPayment model', () {
    test('parses all payment fields', () {
      final payment = WorkerPayment.fromJson(workerPaymentJson());

      expect(payment.id, 20);
      expect(payment.eventWorkerId, 10);
      expect(payment.amount, '500.00');
      expect(payment.paymentDate, '2026-12-18');

      expect(payment.paymentMethod, WorkerPaymentMethod.upi);

      expect(payment.paymentReference, 'TEST123');

      expect(payment.requestId, '550e8400-e29b-41d4-a716-446655440000');

      expect(payment.recordedBy, 1);

      expect(payment.createdAt, DateTime.parse(testTimestamp));
    });

    test('accepts nullable payment reference', () {
      final json = workerPaymentJson();
      json['payment_reference'] = null;

      final payment = WorkerPayment.fromJson(json);

      expect(payment.paymentReference, isNull);
    });

    test('accepts nullable recorder for historical payments', () {
      final json = workerPaymentJson();
      json['recorded_by'] = null;

      final payment = WorkerPayment.fromJson(json);

      expect(payment.recordedBy, isNull);
    });

    test('preserves business date without timezone conversion', () {
      final json = workerPaymentJson();
      json['payment_date'] = '2026-12-19';

      final payment = WorkerPayment.fromJson(json);

      expect(payment.paymentDate, '2026-12-19');

      expect(payment.toJson()['payment_date'], '2026-12-19');
    });

    test('serializes and parses payment records', () {
      final original = WorkerPayment.fromJson(workerPaymentJson());

      final restored = WorkerPayment.fromJson(original.toJson());

      expect(restored.toJson(), original.toJson());
    });
  });

  group('EventWorkerSummary model', () {
    test('parses consolidated wage information', () {
      final summary = EventWorkerSummary.fromJson(workerSummaryJson());

      expect(summary.eventId, 12);
      expect(summary.totalWorkers, 1);
      expect(summary.totalAgreedWages, '1500.00');
      expect(summary.totalEarnedWages, '1500.00');
      expect(summary.totalPaid, '500.00');
      expect(summary.totalPending, '1000.00');

      expect(summary.unconfirmedWorkers, 0);
      expect(summary.unpaidWorkers, 0);
      expect(summary.partiallyPaidWorkers, 1);
      expect(summary.fullyPaidWorkers, 0);

      expect(summary.workers.length, 1);
      expect(summary.workers.single.workerName, 'Ramesh');

      expect(summary.hasWorkers, isTrue);
      expect(summary.hasUnconfirmedWages, isFalse);
      expect(summary.hasOutstandingPayments, isTrue);
      expect(summary.isFullySettled, isFalse);
    });

    test('creates an empty event summary', () {
      final summary = EventWorkerSummary.empty(12);

      expect(summary.eventId, 12);
      expect(summary.totalWorkers, 0);
      expect(summary.totalAgreedWages, '0.00');
      expect(summary.totalEarnedWages, '0.00');
      expect(summary.totalPaid, '0.00');
      expect(summary.totalPending, '0.00');
      expect(summary.workers, isEmpty);

      expect(summary.hasWorkers, isFalse);
      expect(summary.hasUnconfirmedWages, isFalse);
      expect(summary.hasOutstandingPayments, isFalse);
      expect(summary.isFullySettled, isFalse);
    });

    test('identifies unconfirmed wages', () {
      final json = workerSummaryJson();

      json['total_earned_wages'] = '0.00';
      json['total_paid'] = '0.00';
      json['total_pending'] = '0.00';

      json['unconfirmed_workers'] = 1;
      json['partially_paid_workers'] = 0;

      json['workers'] = [
        eventWorkerJson(
          earnedWage: null,
          paidAmount: '0.00',
          pendingAmount: null,
          paymentStatus: 'not_confirmed',
        ),
      ];

      final summary = EventWorkerSummary.fromJson(json);

      expect(summary.hasUnconfirmedWages, isTrue);
      expect(summary.hasOutstandingPayments, isFalse);
      expect(summary.isFullySettled, isFalse);
    });

    test('identifies fully settled event wages', () {
      final json = workerSummaryJson();

      json['total_paid'] = '1500.00';
      json['total_pending'] = '0.00';

      json['partially_paid_workers'] = 0;
      json['fully_paid_workers'] = 1;

      json['workers'] = [
        eventWorkerJson(
          earnedWage: '1500.00',
          paidAmount: '1500.00',
          pendingAmount: '0.00',
          paymentStatus: 'paid',
        ),
      ];

      final summary = EventWorkerSummary.fromJson(json);

      expect(summary.hasOutstandingPayments, isFalse);
      expect(summary.isFullySettled, isTrue);
    });

    test('prevents mutation of parsed worker list', () {
      final summary = EventWorkerSummary.fromJson(workerSummaryJson());

      expect(() => summary.workers.clear(), throwsUnsupportedError);
    });

    test('serializes and parses event summaries', () {
      final original = EventWorkerSummary.fromJson(workerSummaryJson());

      final restored = EventWorkerSummary.fromJson(original.toJson());

      expect(restored.toJson(), original.toJson());
    });

    test('serializes empty summaries', () {
      final original = EventWorkerSummary.empty(12);

      final restored = EventWorkerSummary.fromJson(original.toJson());

      expect(restored.toJson(), original.toJson());
    });
  });
}
