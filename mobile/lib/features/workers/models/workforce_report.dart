import 'worker.dart';

typedef Json = Map<String, dynamic>;

enum WorkPeriod {
  today('today'),
  thisWeek('this_week'),
  lastWeek('last_week'),
  thisMonth('this_month'),
  lastMonth('last_month'),
  thisYear('this_year'),
  lastYear('last_year'),
  allTime('all_time'),
  custom('custom');

  const WorkPeriod(this.key);
  final String key;
}

typedef WorkRange = ({WorkPeriod period, String? from, String? to});
WorkRange periodRange(WorkPeriod period) =>
    (period: period, from: null, to: null);

String _money(Json data, String key) {
  final value = data[key];
  if (value is! String || !RegExp(r'^\d+\.\d{2}$').hasMatch(value)) {
    throw const FormatException('Invalid decimal');
  }
  return value;
}

int _count(Json data, String key) {
  final value = data[key];
  if (value is! int || value < 0) throw const FormatException('Invalid count');
  return value;
}

String _date(String value) {
  if (value.length != 10 ||
      DateTime.parse(value).toIso8601String().split('T').first != value) {
    throw const FormatException('Invalid date');
  }
  return value;
}

class WageMetrics {
  WageMetrics.fromJson(Json j)
    : assigned = _count(j, 'assigned_events'),
      worked = _count(j, 'worked_events'),
      assignments = _count(j, 'assignments'),
      confirmed = _count(j, 'confirmed_assignments'),
      unconfirmed = _count(j, 'unconfirmed_assignments'),
      assignedWorkers = _count(j, 'assigned_workers'),
      workedWorkers = _count(j, 'worked_workers'),
      unpaid = _count(j, 'unpaid_assignments'),
      partial = _count(j, 'partial_assignments'),
      oldest = j['oldest_outstanding_date'] == null
          ? null
          : _date(j['oldest_outstanding_date']),
      agreed = _money(j, 'agreed_wages'),
      unconfirmedAgreed = _money(j, 'unconfirmed_agreed_wages'),
      earned = _money(j, 'earned_wages'),
      allocated = _money(j, 'allocated_paid_amount'),
      outstanding = _money(j, 'outstanding_amount'),
      allOutstanding = _money(j, 'all_time_outstanding_amount'),
      cash = _money(j, 'cash_paid_in_period'),
      average = _money(j, 'average_earned_wage'),
      highest = _money(j, 'highest_earned_wage');
  final int assigned,
      worked,
      assignments,
      confirmed,
      unconfirmed,
      assignedWorkers,
      workedWorkers,
      unpaid,
      partial;
  final String agreed,
      unconfirmedAgreed,
      earned,
      allocated,
      outstanding,
      allOutstanding,
      cash,
      average,
      highest;
  final String? oldest;
}

class WorkforceSummary {
  WorkforceSummary.fromJson(Json j)
    : worker = j['worker'] == null ? null : Worker.fromJson(j['worker']),
      metrics = WageMetrics.fromJson(j),
      wageCost = _money(j, 'wage_cost'),
      earnings = {
        if (j['earnings_by_period'] != null)
          for (final p in const [
            WorkPeriod.today,
            WorkPeriod.thisWeek,
            WorkPeriod.thisMonth,
            WorkPeriod.thisYear,
            WorkPeriod.allTime,
          ])
            p: _money(j['earnings_by_period'], p.key),
      },
      total = _count(j, 'total_workers'),
      active = _count(j, 'active_workers'),
      inactive = _count(j, 'inactive_workers'),
      from = j['period'] == 'all_time' ? null : _date(j['from']),
      to = j['period'] == 'all_time' ? null : _date(j['to']);
  final Worker? worker;
  final WageMetrics metrics;
  final String wageCost;
  final Map<WorkPeriod, String> earnings;
  final int total, active, inactive;
  final String? from, to;
}

sealed class ReportItem {}

/// The same per-worker metrics back directory, ranking and balance rows.
class WorkerRow extends ReportItem {
  WorkerRow.fromJson(Json j)
    : worker = Worker.fromJson(j['worker']),
      latestTitle = j['latest_event_title'] as String?,
      latestDate = j['latest_event_date'] == null
          ? null
          : _date(j['latest_event_date']),
      latestCost = j['latest_event_cost'] == null
          ? null
          : _money(j, 'latest_event_cost'),
      rank = j['rank'] as int?,
      metrics = WageMetrics.fromJson(j);
  final Worker worker;
  final int? rank;
  final String? latestTitle, latestDate, latestCost;
  final WageMetrics metrics;
}

class WorkEvent extends ReportItem {
  WorkEvent.fromJson(Json j)
    : assignment = EventWorker.fromJson(j),
      title = j['event_title'],
      date = _date(j['event_date']),
      venue = j['venue'],
      status = j['event_status'],
      activity = DateTime.parse(j['last_activity_at']) {
    _money(j, 'agreed_wage');
    _money(j, 'paid_amount');
    if (assignment.isWageConfirmed) {
      _money(j, 'earned_wage');
      _money(j, 'pending_amount');
    }
    if (!j.containsKey('earned_wage') ||
        (assignment.paymentStatus == WorkerPaymentStatus.notConfirmed) ==
            assignment.isWageConfirmed ||
        !const ['completed', 'running', 'upcoming'].contains(status)) {
      throw const FormatException('Invalid assignment');
    }
  }
  final EventWorker assignment;
  final String title, date, venue, status;
  final DateTime activity;
}

class WorkPayment extends ReportItem {
  WorkPayment.fromJson(Json j)
    : payment = WorkerPayment.fromJson(j),
      eventId = j['event_id'],
      title = j['event_title'] {
    _money(j, 'amount');
    _date(payment.paymentDate);
  }
  final WorkerPayment payment;
  final int eventId;
  final String title;
}

class EarningsBucket extends ReportItem {
  EarningsBucket.fromJson(Json j)
    : start = _date(j['start']),
      earned = _money(j, 'earned_wages'),
      cash = _money(j, 'cash_paid_in_period');
  final String start, earned, cash;
}

class ReportPage {
  ReportPage({
    required List<ReportItem> items,
    required this.page,
    required this.pages,
    this.interval,
  }) : items = List.unmodifiable(items);
  factory ReportPage.fromJson(
    Json j,
    ReportItem Function(Json) parse, {
    bool trend = false,
  }) {
    final items = (j['items'] as List).map((item) => parse(item)).toList();
    if (trend) {
      final interval = j['interval'];
      if (!const ['day', 'month', 'year'].contains(interval)) {
        throw const FormatException('Invalid interval');
      }
      return ReportPage(items: items, page: 1, pages: 1, interval: interval);
    }
    final Json meta = j['pagination'];
    final page = _count(meta, 'page'),
        pages = _count(meta, 'total_pages'),
        size = _count(meta, 'page_size'),
        total = _count(meta, 'total');
    if (page == 0 ||
        size == 0 ||
        size > 100 ||
        pages != (total + size - 1) ~/ size ||
        items.length != (total - (page - 1) * size).clamp(0, size)) {
      throw const FormatException('Invalid pagination');
    }
    return ReportPage(items: items, page: page, pages: pages);
  }
  final List<ReportItem> items;
  final int page, pages;
  final String? interval;
  bool get hasMore => page < pages;
}

enum WorkSection {
  overview,
  directory,
  outstanding,
  rankings,
  activity,
  unconfirmed,
  events,
  payments,
  earnings,
}

typedef WorkQuery = ({
  WorkRange range,
  int? workerId,
  WorkSection section,
  String search,
  String filter,
  String sort,
  int size,
});
