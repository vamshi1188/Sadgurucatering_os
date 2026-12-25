import 'analytics.dart';
import 'dashboard_date_range.dart';

typedef ScheduleQuery = ({
  DashboardDateRange? range,
  String? status,
  String? staff,
  bool future,
  int offset,
  String search,
});

class ScheduledEvent {
  ScheduledEvent.fromJson(Json json)
    : id = json['id'] as int,
      title = json['title'] as String,
      date = json['event_date'] as String,
      venue = json['venue'] as String,
      guests = json['guest_count'] as int,
      status = json['status'] as String,
      regular = json['regular_assignments'] as int,
      serving = json['serving_assignments'] as int;
  final int id, guests, regular, serving;
  final String title, date, venue, status;
}

typedef DayCount = ({int events, int guests});
DayCount _count(Json json) =>
    (events: json['events'] as int, guests: json['guests'] as int);
Map<String, DayCount> _markers(Json json) => {
  for (final item in json['days'] as List) item['date'] as String: _count(item),
};

class Schedule {
  Schedule.fromJson(Json json)
    : events = [
        for (final item in json['events'] as List)
          ScheduledEvent.fromJson(item),
      ],
      markers = _markers(json),
      total = json['total'] as int,
      upcoming = json['upcoming'] as int,
      running = json['running'] as int,
      completed = json['completed'] as int,
      guests = json['guests'] as int,
      unique = json['unique_workers'] as int,
      regular = json['regular_assignments'] as int,
      serving = json['serving_assignments'] as int,
      assigned = json['assigned'] as int,
      unassigned = json['unassigned'] as int,
      repeat = json['repeat_workers'] as int;
  final int total,
      upcoming,
      running,
      completed,
      guests,
      unique,
      regular,
      serving,
      assigned,
      unassigned,
      repeat;
  final List<ScheduledEvent> events;
  final Map<String, DayCount> markers;
}

class Upcoming {
  Upcoming.fromJson(Json json)
    : tomorrow = _count(json['tomorrow']),
      week = _count(json['week']),
      month = _count(json['month']),
      markers = _markers(json);
  final DayCount tomorrow, week, month;
  final Map<String, DayCount> markers;
}
