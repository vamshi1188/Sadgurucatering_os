import '../models/dashboard_date_range.dart';
import '../models/dashboard_period.dart';

/// Dates are civil days in India. Use UTC containers so the phone's daylight
/// saving changes cannot shift a month boundary or skip a date in a range.
DateTime indiaToday([DateTime? instant]) {
  final india = (instant ?? DateTime.now()).toUtc().add(
    const Duration(hours: 5, minutes: 30),
  );
  return DateTime.utc(india.year, india.month, india.day);
}

String dayKey(DateTime day) => day.toIso8601String().split('T').first;
DashboardDateRange days(DateTime from, DateTime to) =>
    (from: dayKey(from), to: dayKey(to));

DashboardDateRange eventRange(EventPeriod period, DateTime today) {
  DateTime after(int n) => DateTime.utc(today.year, today.month, today.day + n);
  final month = today.month + (period == EventPeriod.nextMonth ? 1 : 0);
  return switch (period) {
    EventPeriod.today => days(today, today),
    EventPeriod.tomorrow => days(after(1), after(1)),
    EventPeriod.next7 => days(after(1), after(7)),
    EventPeriod.next15 => days(after(1), after(15)),
    EventPeriod.next30 => days(after(1), after(30)),
    EventPeriod.thisMonth || EventPeriod.nextMonth => days(
      DateTime.utc(today.year, month),
      DateTime.utc(today.year, month + 1, 0),
    ),
    EventPeriod.custom => throw ArgumentError('Pass a selected custom range'),
  };
}
