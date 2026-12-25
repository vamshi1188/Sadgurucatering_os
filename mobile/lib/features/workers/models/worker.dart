/// Represents the settlement status of event wages.
enum WorkerPaymentStatus {
  notConfirmed('not_confirmed'),
  unpaid('unpaid'),
  partial('partial'),
  paid('paid');

  const WorkerPaymentStatus(this.value);

  final String value;

  static WorkerPaymentStatus fromValue(String value) {
    return WorkerPaymentStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () =>
          throw FormatException('Unknown worker payment status: $value'),
    );
  }
}

/// Represents supported worker payment methods.
enum WorkerPaymentMethod {
  cash('cash'),
  upi('upi'),
  bankTransfer('bank_transfer'),
  other('other');

  const WorkerPaymentMethod(this.value);

  final String value;

  static WorkerPaymentMethod fromValue(String value) {
    return WorkerPaymentMethod.values.firstWhere(
      (method) => method.value == value,
      orElse: () =>
          throw FormatException('Unknown worker payment method: $value'),
    );
  }
}

/// Represents a reusable worker profile.
class Worker {
  const Worker({
    required this.id,
    required this.name,
    required this.phone,
    this.address,
    required this.defaultRole,
    required this.active,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final String? phone, address;
  final String? defaultRole;
  final bool active;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Worker.fromJson(Map<String, dynamic> json) {
    return Worker(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      phone: json['phone'] as String?,
      address: json['address'] as String?,
      defaultRole: json['default_role'] as String?,
      active: json['active'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      if (address != null) 'address': address,
      'default_role': defaultRole,
      'active': active,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

/// Represents a worker assigned to a catering event.
class EventWorker {
  const EventWorker({
    required this.id,
    required this.eventId,
    required this.workerId,
    required this.workerName,
    required this.workRole,
    required this.agreedWage,
    required this.earnedWage,
    required this.paidAmount,
    required this.pendingAmount,
    required this.paymentStatus,
    required this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int eventId;
  final int workerId;
  final String workerName;
  final String workRole;

  // Monetary values remain strings to preserve precision.
  final String agreedWage;
  final String? earnedWage;
  final String paidAmount;
  final String? pendingAmount;

  final WorkerPaymentStatus paymentStatus;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isWageConfirmed => earnedWage != null;

  bool get isFullyPaid => paymentStatus == WorkerPaymentStatus.paid;

  bool get hasPendingWages =>
      paymentStatus == WorkerPaymentStatus.unpaid ||
      paymentStatus == WorkerPaymentStatus.partial;

  bool get canRecordPayment => isWageConfirmed && hasPendingWages;

  factory EventWorker.fromJson(Map<String, dynamic> json) {
    return EventWorker(
      id: (json['id'] as num).toInt(),
      eventId: (json['event_id'] as num).toInt(),
      workerId: (json['worker_id'] as num).toInt(),
      workerName: json['worker_name'] as String,
      workRole: json['work_role'] as String,
      agreedWage: json['agreed_wage'] as String,
      earnedWage: json['earned_wage'] as String?,
      paidAmount: json['paid_amount'] as String,
      pendingAmount: json['pending_amount'] as String?,
      paymentStatus: WorkerPaymentStatus.fromValue(
        json['payment_status'] as String,
      ),
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'event_id': eventId,
      'worker_id': workerId,
      'worker_name': workerName,
      'work_role': workRole,
      'agreed_wage': agreedWage,
      'earned_wage': earnedWage,
      'paid_amount': paidAmount,
      'pending_amount': pendingAmount,
      'payment_status': paymentStatus.value,
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

/// Represents an individual worker wage payment.
class WorkerPayment {
  const WorkerPayment({
    required this.id,
    required this.eventWorkerId,
    this.payer,
    this.serving = false,
    required this.amount,
    required this.paymentDate,
    required this.paymentMethod,
    required this.paymentReference,
    required this.requestId,
    required this.recordedBy,
    required this.createdAt,
  });

  final int id;
  final int eventWorkerId;
  final String? payer;
  final bool serving;
  final String amount;

  // A business date, not a UTC timestamp.
  final String paymentDate;

  final WorkerPaymentMethod paymentMethod;
  final String? paymentReference;
  final String requestId;
  final int? recordedBy;
  final DateTime createdAt;

  factory WorkerPayment.fromJson(Map<String, dynamic> json) {
    return WorkerPayment(
      id: (json['id'] as num).toInt(),
      eventWorkerId: (json['group_id'] ?? json['event_worker_id']) as int,
      serving: json['group_id'] != null,
      payer: json['payer'],
      amount: json['amount'] as String,
      paymentDate: json['payment_date'] as String,
      paymentMethod: WorkerPaymentMethod.fromValue(
        json['payment_method'] as String,
      ),
      paymentReference: json['payment_reference'] as String?,
      requestId: json['request_id'] as String,
      recordedBy: (json['recorded_by'] as num?)?.toInt(),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (serving)
        'group_id': eventWorkerId
      else
        'event_worker_id': eventWorkerId,
      if (payer != null) 'payer': payer,
      'amount': amount,
      'payment_date': paymentDate,
      'payment_method': paymentMethod.value,
      'payment_reference': paymentReference,
      'request_id': requestId,
      'recorded_by': recordedBy,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

/// Represents consolidated worker wages for an event.
class EventWorkerSummary {
  const EventWorkerSummary({
    required this.eventId,
    required this.totalWorkers,
    required this.totalAgreedWages,
    required this.totalEarnedWages,
    required this.totalPaid,
    required this.totalPending,
    required this.unconfirmedWorkers,
    required this.unpaidWorkers,
    required this.partiallyPaidWorkers,
    required this.fullyPaidWorkers,
    required this.workers,
  });

  final int eventId;
  final int totalWorkers;

  final String totalAgreedWages;
  final String totalEarnedWages;
  final String totalPaid;
  final String totalPending;

  final int unconfirmedWorkers;
  final int unpaidWorkers;
  final int partiallyPaidWorkers;
  final int fullyPaidWorkers;

  final List<EventWorker> workers;

  bool get hasWorkers => totalWorkers > 0;

  bool get hasUnconfirmedWages => unconfirmedWorkers > 0;

  bool get hasOutstandingPayments =>
      unpaidWorkers > 0 || partiallyPaidWorkers > 0;

  bool get isFullySettled => hasWorkers && fullyPaidWorkers == totalWorkers;

  factory EventWorkerSummary.empty(int eventId) {
    return EventWorkerSummary(
      eventId: eventId,
      totalWorkers: 0,
      totalAgreedWages: '0.00',
      totalEarnedWages: '0.00',
      totalPaid: '0.00',
      totalPending: '0.00',
      unconfirmedWorkers: 0,
      unpaidWorkers: 0,
      partiallyPaidWorkers: 0,
      fullyPaidWorkers: 0,
      workers: const [],
    );
  }

  factory EventWorkerSummary.fromJson(Map<String, dynamic> json) {
    final records = json['workers'] as List;

    return EventWorkerSummary(
      eventId: (json['event_id'] as num).toInt(),
      totalWorkers: (json['total_workers'] as num).toInt(),
      totalAgreedWages: json['total_agreed_wages'] as String,
      totalEarnedWages: json['total_earned_wages'] as String,
      totalPaid: json['total_paid'] as String,
      totalPending: json['total_pending'] as String,
      unconfirmedWorkers: (json['unconfirmed_workers'] as num).toInt(),
      unpaidWorkers: (json['unpaid_workers'] as num).toInt(),
      partiallyPaidWorkers: (json['partially_paid_workers'] as num).toInt(),
      fullyPaidWorkers: (json['fully_paid_workers'] as num).toInt(),
      workers: List<EventWorker>.unmodifiable(
        records.map(
          (item) =>
              EventWorker.fromJson(Map<String, dynamic>.from(item as Map)),
        ),
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'event_id': eventId,
      'total_workers': totalWorkers,
      'total_agreed_wages': totalAgreedWages,
      'total_earned_wages': totalEarnedWages,
      'total_paid': totalPaid,
      'total_pending': totalPending,
      'unconfirmed_workers': unconfirmedWorkers,
      'unpaid_workers': unpaidWorkers,
      'partially_paid_workers': partiallyPaidWorkers,
      'fully_paid_workers': fullyPaidWorkers,
      'workers': workers
          .map((worker) => worker.toJson())
          .toList(growable: false),
    };
  }
}
