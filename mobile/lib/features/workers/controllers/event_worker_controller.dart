import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_exception.dart';
import '../models/worker.dart';
import '../models/serving.dart';
import '../services/worker_service_contract.dart';
import 'payment_recovery.dart';

export 'payment_recovery.dart' show PendingWorkerPayment;

class EventWorkerController extends ChangeNotifier {
  EventWorkerController({
    required this.eventId,
    this.recovery,
    this.onAssignmentsChanged,
    required this.service,
    String Function()? requestIdFactory,
  }) : _requestIdFactory = requestIdFactory ?? _generateRequestId,
       _summary = EventWorkerSummary.empty(eventId);

  final PaymentRecovery? recovery;
  final VoidCallback? onAssignmentsChanged;
  final int eventId;
  final WorkerServiceContract service;
  final String Function() _requestIdFactory;

  EventWorkerSummary _summary;
  ServingGroup? group;
  bool servingFailed = false;
  Future<void> _loadGroup() async {
    final serving = service.serving;
    if (serving == null) return;
    try {
      final value = await serving.group(eventId);
      if (!_isDisposed) {
        group = value;
        servingFailed = false;
      }
    } catch (_) {
      if (!_isDisposed) servingFailed = true;
    }
  }

  Future<bool> saveGroup(int count, String rate) async {
    final serving = service.serving;
    if (serving == null ||
        isStale ||
        paymentBlocked ||
        servingFailed ||
        group?.confirmed == true) {
      return false;
    }
    return await _runMutation(() async {
          await serving.save(eventId, group, count, rate);
          return true;
        }) ??
        false;
  }

  Future<bool> confirmGroup(ServingGroup current) async {
    final serving = service.serving;
    if (serving == null ||
        servingFailed ||
        isStale ||
        paymentBlocked ||
        group != current ||
        current.confirmed) {
      return false;
    }
    return await _runMutation(() async {
          await serving.confirm(current);
          return true;
        }) ??
        false;
  }

  AppError? _error;

  bool _isLoading = false;
  bool _isMutating = false;
  bool _isLoadingPayments = false;
  bool _isDisposed = false;
  bool _hasLoaded = false;
  bool _isStale = false;

  List<WorkerPayment> _payments = const [];

  int? _paymentAssignmentId;

  PendingWorkerPayment? _pendingPayment;

  EventWorkerSummary get summary => _summary;

  List<EventWorker> get workers => List.unmodifiable(_summary.workers);

  List<WorkerPayment> get payments => List.unmodifiable(_payments);

  int? get paymentAssignmentId => _paymentAssignmentId;

  AppError? get error => _error;

  bool get isLoading => _isLoading;
  bool get isMutating => _isMutating;
  bool get isLoadingPayments => _isLoadingPayments;
  bool get hasLoaded => _hasLoaded;
  bool get isStale => _isStale;

  bool get isBusy => _isLoading || _isMutating || _isLoadingPayments;

  bool get isEmpty => _summary.workers.isEmpty;

  int get totalWorkers => _summary.totalWorkers;

  String get totalAgreedWages => _summary.totalAgreedWages;

  String get totalEarnedWages => _summary.totalEarnedWages;

  String get totalPaid => _summary.totalPaid;

  String get totalPending => _summary.totalPending;

  PendingWorkerPayment? get pendingPayment {
    if (recovery == null) return _pendingPayment;
    final intent = recovery!.pending;
    return intent != null &&
            (intent.serving
                ? group?.id == intent.assignmentId
                : findAssignment(intent.assignmentId) != null)
        ? intent
        : null;
  }

  bool get hasPendingPayment => pendingPayment != null;
  bool get paymentBlocked =>
      recovery != null &&
      (!recovery!.ready || recovery!.busy || recovery!.pending != null);

  Future<void> _refreshWages() async {
    late EventWorkerSummary summary;
    await Future.wait<void>([
      service.getEventWorkers(eventId).then((value) {
        summary = value;
      }),
      _loadGroup(),
    ]);
    if (!_isDisposed) _applySummary(summary);
  }

  /// Load the event wage summary from the backend.
  Future<void> load() async {
    if (_isDisposed || isBusy) {
      return;
    }

    _isLoading = true;
    _error = null;
    _notify();

    try {
      await _refreshWages();
    } on ApiException catch (exception) {
      if (!_isDisposed) {
        _error = ErrorHandler.fromApiException(exception);
        _isStale = true;
      }
    } finally {
      if (!_isDisposed) {
        _isLoading = false;
        _notify();
      }
    }
  }

  Future<void> refresh() => load();

  Future<void> retry() => load();

  /// Find a worker assignment in the current event.
  EventWorker? findAssignment(int assignmentId) {
    for (final worker in _summary.workers) {
      if (worker.id == assignmentId) {
        return worker;
      }
    }

    return null;
  }

  bool isWorkerAssigned(int workerId) {
    return _summary.workers.any((worker) => worker.workerId == workerId);
  }

  /// Assign an existing worker to this event.
  Future<EventWorker?> assignWorker({
    required int workerId,
    required String workRole,
    required String agreedWage,
    String? notes,
  }) async {
    if (hasPendingPayment) {
      return null;
    }

    return _runMutation(
      () => service.assignWorker(
        eventId: eventId,
        workerId: workerId,
        workRole: workRole,
        agreedWage: agreedWage,
        notes: notes,
      ),
    );
  }

  Future<bool> removeAssignment(int id) async {
    final assignment = findAssignment(id);
    if (isStale ||
        paymentBlocked ||
        assignment == null ||
        assignment.isWageConfirmed ||
        assignment.paidAmount != '0.00') {
      return false;
    }
    return await _runMutation(() async {
          await service.removeAssignment(id);
          return true;
        }) ??
        false;
  }

  /// Update assignment details and earned wages.
  Future<EventWorker?> updateEventWorker({
    required int assignmentId,
    required String workRole,
    required String agreedWage,
    required String? earnedWage,
    String? notes,
  }) async {
    if (hasPendingPayment || findAssignment(assignmentId) == null) {
      return null;
    }

    return _runMutation(
      () => service.updateEventWorker(
        assignmentId: assignmentId,
        workRole: workRole,
        agreedWage: agreedWage,
        earnedWage: earnedWage,
        notes: notes,
      ),
    );
  }

  /// Confirm earned wages while preserving assignment details.
  Future<EventWorker?> confirmWages({
    required int assignmentId,
    required String earnedWage,
  }) async {
    if (isStale) {
      return null;
    }

    final assignment = findAssignment(assignmentId);

    if (assignment == null) {
      return null;
    }

    return updateEventWorker(
      assignmentId: assignmentId,
      workRole: assignment.workRole,
      agreedWage: assignment.agreedWage,
      earnedWage: earnedWage,
      notes: assignment.notes,
    );
  }

  /// Retrieve payment history for a worker assignment.
  Future<List<WorkerPayment>?> loadPayments(int assignmentId) async {
    if (_isDisposed || isBusy || findAssignment(assignmentId) == null) {
      return null;
    }

    _isLoadingPayments = true;
    _paymentAssignmentId = assignmentId;
    _payments = const [];
    _error = null;

    _notify();

    try {
      final payments = await service.getPayments(assignmentId);

      if (!_isDisposed) {
        _payments = List.unmodifiable(payments);
      }

      return payments;
    } on ApiException catch (exception) {
      if (!_isDisposed) {
        _error = ErrorHandler.fromApiException(exception);
      }

      return null;
    } finally {
      if (!_isDisposed) {
        _isLoadingPayments = false;
        _notify();
      }
    }
  }

  /// Start a new wage payment.
  ///
  /// A new payment cannot be submitted while an earlier
  /// payment has an unresolved outcome.
  Future<WorkerPayment?> recordPayment({
    required int assignmentId,
    required String amount,
    required String paymentDate,
    required WorkerPaymentMethod paymentMethod,
    String? paymentReference,
    String? payer,
    bool serving = false,
  }) async {
    if (_isDisposed ||
        isBusy ||
        hasPendingPayment ||
        paymentBlocked ||
        !_hasLoaded ||
        _isStale) {
      return null;
    }

    final assignment = findAssignment(assignmentId);

    if (serving
        ? (servingFailed ||
              group?.id != assignmentId ||
              !group!.payable ||
              recovery == null)
        : (assignment == null || !assignment.canRecordPayment)) {
      return null;
    }

    final payment = PendingWorkerPayment(
      assignmentId: assignmentId,
      amount: amount.trim(),
      paymentDate: paymentDate.trim(),
      paymentMethod: paymentMethod,
      requestId: _requestIdFactory(),
      paymentReference: paymentReference?.trim(),
      payer: payer,
      serving: serving,
    );

    return _runMutation(() async {
      if (recovery == null) _pendingPayment = payment;

      return _submitPayment(payment, isRetry: false);
    });
  }

  /// Retry an unresolved payment using the original UUID
  /// and unchanged payment details.
  Future<WorkerPayment?> retryPendingPayment() async {
    final payment = pendingPayment;

    if (payment == null || _isDisposed || isBusy) {
      return null;
    }

    return _runMutation(() => _submitPayment(payment, isRetry: true));
  }

  Future<WorkerPayment> _submitPayment(
    PendingWorkerPayment payment, {
    required bool isRetry,
  }) async {
    // Payment history may change after this operation.
    _payments = const [];
    _paymentAssignmentId = null;

    if (recovery != null) return recovery!.record(payment, retry: isRetry);
    try {
      final result = await payment.send(service);
      _pendingPayment = null;

      return result;
    } on ApiException catch (exception) {
      final status = exception.statusCode;

      // A definitive rejection of the initial request
      // permits the user to correct the payment details.
      final definitiveRejection =
          status == 400 ||
          status == 401 ||
          status == 403 ||
          status == 404 ||
          status == 409 ||
          status == 422;

      if (!isRetry && definitiveRejection) {
        _pendingPayment = null;
      }

      // Preserve the original request after uncertain
      // outcomes such as timeouts or connection failures.
      rethrow;
    }
  }

  /// Execute a mutation and refresh authoritative totals.
  Future<T?> _runMutation<T>(Future<T> Function() operation) async {
    if (_isDisposed || isBusy) {
      return null;
    }

    _isMutating = true;
    _error = null;

    _notify();

    try {
      final result = await operation();
      if (!_isDisposed) onAssignmentsChanged?.call();

      if (_isDisposed) {
        return result;
      }

      try {
        await _refreshWages();
      } on ApiException catch (exception) {
        if (!_isDisposed) {
          _error = ErrorHandler.fromApiException(exception);
          _isStale = true;
        }
      }

      // The write succeeded even if refreshing failed.
      return result;
    } on ApiException catch (exception) {
      if (!_isDisposed) {
        _error = ErrorHandler.fromApiException(exception);
        _isStale = true;
      }

      return null;
    } finally {
      if (!_isDisposed) {
        _isMutating = false;
        _notify();
      }
    }
  }

  void _applySummary(EventWorkerSummary summary) {
    _summary = summary;
    _hasLoaded = true;
    _isStale = false;
  }

  void clearError() {
    if (_isDisposed || _error == null) {
      return;
    }

    _error = null;
    _notify();
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Generate a cryptographically random UUID version 4.
  static String _generateRequestId() {
    final random = Random.secure();

    final bytes = List<int>.generate(16, (_) => random.nextInt(256));

    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
