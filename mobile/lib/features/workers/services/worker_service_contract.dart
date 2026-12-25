import 'serving_service.dart';
import '../models/worker.dart';

/// Defines the operations supported by worker management.
///
/// Controllers depend on this contract instead of directly
/// depending on the HTTP implementation.
abstract interface class WorkerServiceContract {
  ServingService? get serving;

  /// Retrieve worker profiles with optional search
  /// and active status filtering.
  Future<List<Worker>> getWorkers({
    String search = '',
    bool activeOnly = false,
  });

  /// Retrieve an individual worker profile.
  Future<Worker> getWorker(int workerId);

  /// Remove an unpaid event assignment while retaining the profile.
  Future<void> removeAssignment(int id);

  /// Register a new worker.
  Future<Worker> createWorker({
    required String name,
    String? phone,
    String? address,
    String? defaultRole,
  });

  /// Replace the editable fields of a worker profile.
  ///
  /// Null phone or defaultRole values clear those fields.
  Future<Worker> updateWorker({
    required int workerId,
    required String name,
    required bool active,
    String? phone,
    String? address,
    String? defaultRole,
  });

  /// Activate or deactivate a worker without deleting
  /// historical assignments or payments.
  Future<Worker> setWorkerActive({required int workerId, required bool active});

  /// Retrieve consolidated wages and assigned workers
  /// for a specific catering event.
  Future<EventWorkerSummary> getEventWorkers(int eventId);

  /// Assign an existing worker to an event.
  Future<EventWorker> assignWorker({
    required int eventId,
    required int workerId,
    required String workRole,
    required String agreedWage,
    String? notes,
  });

  /// Retrieve an individual event worker assignment.
  Future<EventWorker> getEventWorker(int assignmentId);

  /// Replace editable assignment fields and confirm
  /// or update the worker's earned wages.
  ///
  /// A null earnedWage represents unconfirmed wages.
  /// A value of '0.00' represents confirmed zero wages.
  Future<EventWorker> updateEventWorker({
    required int assignmentId,
    required String workRole,
    required String agreedWage,
    required String? earnedWage,
    String? notes,
  });

  /// Retrieve the payment history of an assignment.
  Future<List<WorkerPayment>> getPayments(
    int assignmentId, {
    bool serving = false,
    String? requestId,
  });

  /// Record a worker wage payment.
  ///
  /// The requestId must be unique for each new payment.
  /// Retries of the same payment must reuse the original
  /// requestId and payment details.
  ///
  /// The backend determines the authenticated recorder.
  Future<WorkerPayment> recordPayment({
    required int assignmentId,
    required String amount,
    required String paymentDate,
    required WorkerPaymentMethod paymentMethod,
    required String requestId,
    String? paymentReference,
    String? payer,
    bool serving = false,
  });
}
