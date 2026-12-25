import 'package:dio/dio.dart';

Map<String, dynamic> dashboardFixture(
  RequestOptions request, {
  bool includeEvent = false,
}) {
  final q = request.queryParameters;
  final date = q['from'] ?? '2026-09-20';
  final to = q['to'] ?? '2026-09-20';
  final people = includeEvent ? 1 : 0;
  final guests = people * 500;
  final totals = {'events': people, 'guests': guests};
  final amounts = {
    'income': includeEvent ? '80000.00' : '0',
    'expenses': includeEvent ? '37200.00' : '0',
    'profit': includeEvent ? '42800.00' : '0',
    'records': people,
  };
  final summary = {
    ...amounts,
    'from': date,
    'to': to,
    'estimated': '0.00',
    'margin': includeEvent ? '53.50' : null,
  };
  return switch (request.path) {
    '/dashboard/calendar' => {
      'events': [
        if (includeEvent)
          {
            'id': 42,
            'title': 'Wedding Reception',
            'venue': 'Sadguru Function Hall',
            'guest_count': guests,
            'event_date': date,
            'status': 'upcoming',
            'regular_assignments': 1,
            'serving_assignments': 9,
          },
      ],
      'total': people,
      'upcoming': people,
      'running': 0,
      'completed': 0,
      'guests': guests,
      'unique_workers': people,
      'regular_assignments': people,
      'serving_assignments': 9 * people,
      'assigned': people,
      'unassigned': 0,
      'repeat_workers': 0,
      'days': [
        if (includeEvent) {...totals, 'date': date},
      ],
    },
    '/dashboard/analytics' => {
      'current': summary,
      'previous': {...summary, 'from': '2026-08-20', 'to': '2026-08-20'},
      'change': {
        'income': '0.00',
        'expenses': '0.00',
        'profit': '0.00',
        'income_percent': null,
        'expenses_percent': null,
        'profit_percent': null,
      },
      'bucket': 'day',
      'trend': [
        if (includeEvent) {...amounts, 'date': date},
      ],
    },
    '/dashboard/workforce' => {
      'from': date,
      'to': to,
      'events': people,
      'active_workers': people,
      'unique_workers': people,
      'regular_assignments': people,
      'serving_assignments': 9 * people,
      'unconfirmed': 0,
      'regular_wages': '5000.00',
      'serving_wages': '7200.00',
      'labour_cost': '12200.00',
      'confirmed': '12200.00',
      'estimated': '0.00',
      'allocated': '3200.00',
      'paid_in_period': '0.00',
      'outstanding': '9000.00',
      'settled_percent': '26.23',
    },
    '/dashboard/upcoming' => {
      'tomorrow': totals,
      'week': totals,
      'month': totals,
      'days': [],
    },
    _ => throw ArgumentError(request.path),
  };
}
