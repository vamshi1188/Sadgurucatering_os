import 'serving_service.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/worker.dart';
import 'worker_service_contract.dart';

/// HTTP implementation of worker management operations.
class WorkerService implements WorkerServiceContract {
  @override
  Future<void> removeAssignment(int id) =>
      _apiClient.delete('/event-workers/$id');

  const WorkerService(this._apiClient, {this.paymentSession});
  final bool Function()? paymentSession;

  final ApiClient _apiClient;
  @override
  ServingService get serving => ServingService(_apiClient, paymentSession);

  /// Retrieve worker profiles with optional search
  /// and active status filtering.
  @override
  Future<List<Worker>> getWorkers({
    String search = '',
    bool activeOnly = false,
  }) async {
    final response = await _apiClient.get<List<Worker>>(
      '/workers',
      queryParameters: {
        if (search.trim().isNotEmpty) 'search': search.trim(),
        'active_only': activeOnly.toString(),
      },
      parser: (data) => _parseList(data, Worker.fromJson),
    );

    return response.data;
  }

  /// Retrieve an individual worker profile.
  @override
  Future<Worker> getWorker(int workerId) async {
    final response = await _apiClient.get<Worker>(
      '/workers/$workerId',
      parser: (data) => _parseObject(data, Worker.fromJson),
    );

    return response.data;
  }

  /// Register a new worker.
  @override
  Future<Worker> createWorker({
    required String name,
    String? phone,
    String? address,
    String? defaultRole,
  }) async {
    final response = await _apiClient.post<Worker>(
      '/workers',
      data: {
        'name': name.trim(),
        'phone': _optionalText(phone),
        if (address != null) 'address': address.trim(),
        'default_role': _optionalText(defaultRole),
      },
      parser: (data) => _parseObject(data, Worker.fromJson),
    );

    return response.data;
  }

  /// Replace the editable fields of a worker profile.
  @override
  Future<Worker> updateWorker({
    required int workerId,
    required String name,
    required bool active,
    String? phone,
    String? address,
    String? defaultRole,
  }) async {
    final response = await _apiClient.put<Worker>(
      '/workers/$workerId',
      data: {
        'name': name.trim(),
        'phone': _optionalText(phone),
        if (address != null) 'address': address.trim(),
        'default_role': _optionalText(defaultRole),
        'active': active,
      },
      parser: (data) => _parseObject(data, Worker.fromJson),
    );

    return response.data;
  }

  /// Activate or deactivate a worker.
  @override
  Future<Worker> setWorkerActive({
    required int workerId,
    required bool active,
  }) async {
    final response = await _apiClient.patch<Worker>(
      '/workers/$workerId/active',
      data: {'active': active},
      parser: (data) => _parseObject(data, Worker.fromJson),
    );

    return response.data;
  }

  /// Retrieve event worker assignments and wage totals.
  @override
  Future<EventWorkerSummary> getEventWorkers(int eventId) async {
    final response = await _apiClient.get<EventWorkerSummary>(
      '/events/$eventId/workers',
      parser: (data) => _parseObject(data, EventWorkerSummary.fromJson),
    );

    return response.data;
  }

  /// Assign an existing worker to an event.
  @override
  Future<EventWorker> assignWorker({
    required int eventId,
    required int workerId,
    required String workRole,
    required String agreedWage,
    String? notes,
  }) async {
    final response = await _apiClient.post<EventWorker>(
      '/events/$eventId/workers',
      data: {
        'worker_id': workerId,
        'work_role': workRole.trim(),
        'agreed_wage': agreedWage.trim(),
        'notes': _optionalText(notes),
      },
      parser: (data) => _parseObject(data, EventWorker.fromJson),
    );

    return response.data;
  }

  /// Retrieve an individual event worker assignment.
  @override
  Future<EventWorker> getEventWorker(int assignmentId) async {
    final response = await _apiClient.get<EventWorker>(
      '/event-workers/$assignmentId',
      parser: (data) => _parseObject(data, EventWorker.fromJson),
    );

    return response.data;
  }

  /// Update assignment information and confirm wages.
  @override
  Future<EventWorker> updateEventWorker({
    required int assignmentId,
    required String workRole,
    required String agreedWage,
    required String? earnedWage,
    String? notes,
  }) async {
    final response = await _apiClient.put<EventWorker>(
      '/event-workers/$assignmentId',
      data: {
        'work_role': workRole.trim(),
        'agreed_wage': agreedWage.trim(),

        // Null explicitly represents unconfirmed wages.
        'earned_wage': earnedWage?.trim(),

        'notes': _optionalText(notes),
      },
      parser: (data) => _parseObject(data, EventWorker.fromJson),
    );

    return response.data;
  }

  /// Retrieve the payment history of an assignment.
  @override
  Future<List<WorkerPayment>> getPayments(
    int assignmentId, {
    bool serving = false,
    String? requestId,
  }) async {
    final response = await _apiClient.get<List<WorkerPayment>>(
      serving
          ? '/serving/$assignmentId/payments'
          : '/event-workers/$assignmentId/payments',
      queryParameters: serving && requestId != null
          ? {'request_id': requestId}
          : null,
      parser: (data) =>
          _parseList(serving ? data['items'] : data, WorkerPayment.fromJson),
    );

    return response.data;
  }

  /// Record a worker wage payment.
  ///
  /// The caller must preserve the original request ID
  /// and payment details when retrying a failed request.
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
    final response = await _apiClient.post<WorkerPayment>(
      serving
          ? '/serving/$assignmentId/payments'
          : '/event-workers/$assignmentId/payments',
      sessionGuard: paymentSession,
      data: {
        'amount': amount.trim(),
        'payment_date': paymentDate.trim(),
        'payment_method': paymentMethod.value,
        'payment_reference': _optionalText(paymentReference),
        'request_id': requestId.trim().toLowerCase(),
        'payer': ?payer,
      },
      parser: (data) => _parseObject(data, WorkerPayment.fromJson),
    );

    return response.data;
  }

  /// Normalize optional text without sending empty strings.
  static String? _optionalText(String? value) {
    final normalized = value?.trim();

    if (normalized == null || normalized.isEmpty) {
      return null;
    }

    return normalized;
  }

  /// Parse a single backend response object.
  static T _parseObject<T>(
    dynamic data,
    T Function(Map<String, dynamic>) parser,
  ) {
    if (data is! Map<String, dynamic>) {
      throw const ApiException(message: 'Invalid server response');
    }

    try {
      return parser(data);
    } on FormatException {
      throw const ApiException(message: 'Invalid server response');
    } on TypeError {
      throw const ApiException(message: 'Invalid server response');
    }
  }

  /// Parse a backend response containing a list.
  static List<T> _parseList<T>(
    dynamic data,
    T Function(Map<String, dynamic>) parser,
  ) {
    if (data is! List) {
      throw const ApiException(message: 'Invalid server response');
    }

    return List<T>.unmodifiable(data.map((item) => _parseObject(item, parser)));
  }
}
