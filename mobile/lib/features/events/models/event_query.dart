import '../../dashboard/models/dashboard_date_range.dart';
import '../../dashboard/models/dashboard_period.dart';
import '../../dashboard/services/dashboard_date_range_service.dart';
import 'event.dart';
import 'event_status.dart';

enum EventDates { all, today, tomorrow, week, month, lastMonth, year, custom }

enum EventSort { recommended, newest, oldest, recent, guests, name }

enum EventGroup { running, overdue, today, tomorrow, upcoming, completed }

class EventQuery {
  String search = '';
  EventStatus? status;
  EventDates dates = EventDates.all;
  DashboardDateRange? custom;
  EventSort sort = EventSort.recommended;

  bool get active =>
      search.isNotEmpty ||
      status != null ||
      dates != EventDates.all ||
      sort != EventSort.recommended;

  DashboardDateRange? range(DateTime today) {
    final y = today.year, m = today.month;
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return switch (dates) {
      EventDates.all => null,
      EventDates.today => eventRange(EventPeriod.today, today),
      EventDates.tomorrow => eventRange(EventPeriod.tomorrow, today),
      EventDates.week => days(monday, monday.add(const Duration(days: 6))),
      EventDates.month => eventRange(EventPeriod.thisMonth, today),
      EventDates.lastMonth => days(
        DateTime.utc(y, m - 1),
        DateTime.utc(y, m, 0),
      ),
      EventDates.year => days(DateTime.utc(y), DateTime.utc(y, 12, 31)),
      EventDates.custom => custom,
    };
  }

  List<Event> apply(List<Event> events, DateTime today) {
    final dates = range(today);
    final term = search.trim().toLowerCase();
    return events
        .where(
          (e) =>
              (status == null || status == e.status) &&
              (dates == null ||
                  (e.eventDate.compareTo(dates.from) >= 0 &&
                      e.eventDate.compareTo(dates.to) <= 0)) &&
              (term.isEmpty ||
                  e.title.toLowerCase().contains(term) ||
                  e.venue.toLowerCase().contains(term) ||
                  '#${e.id}'.contains(term)),
        )
        .toList()
      ..sort(_compare);
  }

  int _compare(Event a, Event b) {
    const priority = {
      EventStatus.running: 0,
      EventStatus.upcoming: 1,
      EventStatus.completed: 2,
    };
    final date = a.eventDate.compareTo(b.eventDate);
    final order = switch (sort) {
      EventSort.recommended =>
        a.status != b.status
            ? priority[a.status]!.compareTo(priority[b.status]!)
            : a.status == EventStatus.completed
            ? -date
            : date,
      EventSort.newest => -date,
      EventSort.oldest => date,
      EventSort.recent => b.createdAt.compareTo(a.createdAt),
      EventSort.guests => b.guestCount.compareTo(a.guestCount),
      EventSort.name => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    };
    return order != 0 ? order : a.id.compareTo(b.id);
  }

  EventGroup? group(Event event, DateTime today) {
    if (sort != EventSort.recommended) return null;
    if (event.status == EventStatus.running) return EventGroup.running;
    if (event.status == EventStatus.completed) return EventGroup.completed;
    final diff = event.eventDate.compareTo(dayKey(today));
    if (diff < 0) return EventGroup.overdue;
    if (diff == 0) return EventGroup.today;
    if (event.eventDate == dayKey(today.add(const Duration(days: 1)))) {
      return EventGroup.tomorrow;
    }
    return EventGroup.upcoming;
  }
}
