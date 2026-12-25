import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/features/dashboard/models/dashboard_period.dart';
import 'package:sadguru_catering/features/dashboard/services/dashboard_date_range_service.dart';

void main() {
  test('Indian day rolls over at 18:30 UTC, even on leap days', () {
    expect(
      dayKey(indiaToday(DateTime.utc(2024, 2, 28, 18, 29, 59))),
      '2024-02-28',
    );
    expect(dayKey(indiaToday(DateTime.utc(2024, 2, 28, 18, 30))), '2024-02-29');
    expect(dayKey(indiaToday(DateTime.utc(2026, 3, 31, 18, 30))), '2026-04-01');
  });
  test('inclusive calendar periods start tomorrow for future windows', () {
    final date = DateTime.utc(2026, 12, 28);
    expect(eventRange(EventPeriod.today, date), (
      from: '2026-12-28',
      to: '2026-12-28',
    ));
    expect(eventRange(EventPeriod.tomorrow, date), (
      from: '2026-12-29',
      to: '2026-12-29',
    ));
    expect(eventRange(EventPeriod.next7, date), (
      from: '2026-12-29',
      to: '2027-01-04',
    ));
    expect(eventRange(EventPeriod.next15, date).to, '2027-01-12');
    expect(eventRange(EventPeriod.next30, date).to, '2027-01-27');
    expect(eventRange(EventPeriod.thisMonth, date), (
      from: '2026-12-01',
      to: '2026-12-31',
    ));
    expect(eventRange(EventPeriod.nextMonth, date), (
      from: '2027-01-01',
      to: '2027-01-31',
    ));
    expect(
      eventRange(EventPeriod.nextMonth, DateTime.utc(2024, 1, 31)).to,
      '2024-02-29',
    );
  });
}
