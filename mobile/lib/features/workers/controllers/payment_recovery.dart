import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_exception.dart';
import '../models/worker.dart';
import '../services/worker_service_contract.dart';

class PendingWorkerPayment {
  const PendingWorkerPayment({
    required this.assignmentId,
    required this.amount,
    required this.paymentDate,
    required this.paymentMethod,
    required this.requestId,
    this.paymentReference,
    this.serving = false,
    this.payer,
  });
  final int assignmentId;
  final String amount, paymentDate, requestId;
  final WorkerPaymentMethod paymentMethod;
  final String? paymentReference, payer;
  final bool serving;

  String encode() => jsonEncode({
    'assignment': assignmentId,
    'amount': amount,
    'date': paymentDate,
    'method': paymentMethod.value,
    'reference': paymentReference,
    'uuid': requestId,
    if (serving) 'serving': true,
    if (payer != null) 'payer': payer,
  });

  factory PendingWorkerPayment.decode(String raw) {
    final Map<String, dynamic> j = jsonDecode(raw);
    return PendingWorkerPayment(
      assignmentId: j['assignment'],
      amount: j['amount'],
      paymentDate: j['date'],
      paymentMethod: WorkerPaymentMethod.fromValue(j['method']),
      requestId: j['uuid'],
      serving: j['serving'] ?? false,
      payer: j['payer'],
      paymentReference: j['reference'],
    );
  }

  bool matches(WorkerPayment p) {
    String normalized(String value) {
      final parts = value.split('.');
      return '${int.parse(parts.first)}.${(parts.length == 1 ? '' : parts.last).padRight(2, '0')}';
    }

    return p.requestId == requestId &&
        p.eventWorkerId == assignmentId &&
        p.serving == serving &&
        p.payer == payer &&
        normalized(p.amount) == normalized(amount) &&
        p.paymentDate == paymentDate &&
        p.paymentMethod == paymentMethod &&
        p.paymentReference == paymentReference;
  }

  Future<WorkerPayment> send(WorkerServiceContract service) =>
      service.recordPayment(
        assignmentId: assignmentId,
        amount: amount,
        paymentDate: paymentDate,
        paymentMethod: paymentMethod,
        requestId: requestId,
        paymentReference: paymentReference,
        payer: payer,
        serving: serving,
      );
}

/// One unresolved record per signed-in owner and API environment. Only explicit
/// operator actions may POST. Startup and storage recovery only read history.
class PaymentRecovery extends ChangeNotifier {
  PaymentRecovery({
    required String environment,
    required this.userId,
    required this.service,
    required this.isCurrent,
    this._storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(
        resetOnError: false,
        storageNamespace: 'worker_intents',
      ),
    ),
  }) : _key =
           'worker_payment_v1_${userId}_${base64Url.encode(utf8.encode(environment))}';

  final int userId;
  final WorkerServiceContract service;
  final bool Function() isCurrent;
  final FlutterSecureStorage _storage;
  final String _key;
  PendingWorkerPayment? _pending;
  PendingWorkerPayment? get pending => _pending;
  bool busy = false, failed = false, ready = false;
  bool _disposed = false;
  // Also serialize across a rapid logout and sign-in in the same process.
  static Future<void>? _last;
  static const _unavailable = ApiException(
    message: 'Payment recovery unavailable',
  );

  void _guard() {
    if (_disposed || !isCurrent()) throw _unavailable;
  }

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    _guard();
    if (busy) throw _unavailable;
    busy = true;
    failed = false;
    notifyListeners();
    final task = (_last ?? Future<void>.value()).then((_) {
      _guard();
      return action();
    });
    final queued = _last = task.then<void>((_) {}, onError: (Object _) {});
    try {
      return await task;
    } on ApiException {
      failed = _pending != null || !ready;
      rethrow;
    } catch (_) {
      failed = true;
      ready = false;
      throw _unavailable;
    } finally {
      if (identical(_last, queued)) _last = null;
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<WorkerPayment?> _history(PendingWorkerPayment intent) async {
    _guard();
    final payments = await service.getPayments(
      intent.assignmentId,
      serving: intent.serving,
      requestId: intent.requestId,
    );
    for (final payment in payments) {
      if (payment.requestId == intent.requestId) {
        if (!intent.matches(payment) || payment.recordedBy != userId) {
          throw _unavailable;
        }
        return payment;
      }
    }
    return null;
  }

  Future<void> _flush() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      const channel = MethodChannel('sadguru/worker_payments');
      if (await channel.invokeMethod<bool>('flush') != true) {
        ready = false;
        throw _unavailable;
      }
    }
  }

  Future<void> _clear() async {
    try {
      await _storage.delete(key: _key);
      await _flush();
      _pending = null;
    } catch (_) {
      // A confirmed write stays successful. Require reconciliation before
      // allowing a new record if the durable slot could not be cleared.
      failed = true;
      ready = false;
    }
  }

  Future<void> restore() async {
    if (busy || _disposed) return;
    try {
      await _exclusive(() async {
        final raw = await _storage.read(key: _key);
        _pending = raw == null ? null : PendingWorkerPayment.decode(raw);
        ready = true;
        if (_pending case final intent?) {
          if (await _history(intent) != null) await _clear();
        }
      });
    } on ApiException {
      // Keep the original slot and present a retry action.
    }
  }

  Future<WorkerPayment> record(
    PendingWorkerPayment intent, {
    required bool retry,
  }) => _exclusive(() async {
    if (!ready) throw _unavailable;
    final raw = await _storage.read(key: _key);
    if (retry) {
      if (raw != intent.encode() || _pending?.requestId != intent.requestId) {
        throw _unavailable;
      }
      final match = await _history(intent);
      if (match != null) {
        await _clear();
        return match;
      }
    } else {
      if (raw != null || _pending != null) {
        ready = false;
        throw _unavailable;
      }
      await _storage.write(key: _key, value: intent.encode());
      _pending = intent;
      if (await _storage.read(key: _key) != intent.encode()) {
        ready = false;
        throw _unavailable;
      }
    }
    await _flush();
    _guard();
    WorkerPayment saved;
    try {
      saved = await intent.send(service);
    } on ApiException catch (e) {
      // Auth failures, timeouts, unknown errors and UUID conflicts stay pending.
      // The server checks idempotency under the assignment lock before balance.
      final rejected =
          !retry && e.statusCode == 400 && e.code == 'INVALID_REQUEST' ||
          e.statusCode == 409 &&
              (e.message == 'payment exceeds pending wages' ||
                  e.message == 'earned wage is not confirmed');
      if (rejected) {
        final match = await _history(intent);
        await _clear();
        if (match != null) return match;
      }
      rethrow;
    }
    if (!intent.matches(saved) || saved.recordedBy != userId) {
      throw _unavailable;
    }
    await _clear();
    return saved;
  });

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
