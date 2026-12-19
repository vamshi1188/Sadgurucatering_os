import 'package:dio/dio.dart';

import '../features/workers/worker_test.dart' as fixtures;

Map<String, dynamic> reportMetrics() => {
  'assigned_events': 1,
  'worked_events': 1,
  'assignments': 1,
  'confirmed_assignments': 1,
  'unconfirmed_assignments': 0,
  'assigned_workers': 1,
  'worked_workers': 1,
  'unpaid_assignments': 0,
  'partial_assignments': 1,
  'oldest_outstanding_date': '2026-12-01',
  'agreed_wages': '3000.00',
  'earned_wages': '3000.00',
  'unconfirmed_agreed_wages': '0.00',
  'allocated_paid_amount': '1000.00',
  'outstanding_amount': '2000.00',
  'all_time_outstanding_amount': '2500.00',
  'cash_paid_in_period': '2500.00',
  'average_earned_wage': '3000.00',
  'highest_earned_wage': '3000.00',
};

Map<String, dynamic> summaryFixture() => {
  ...reportMetrics(),
  'earnings_by_period': {
    'today': '100.00',
    'this_week': '500.00',
    'this_month': '3000.00',
    'this_year': '5000.00',
    'all_time': '5000.00',
  },
  'wage_cost': '4500.00',
  'total_workers': 3,
  'active_workers': 2,
  'inactive_workers': 1,
  'period': 'this_month',
  'from': '2026-12-01',
  'to': '2026-12-31',
  'earned_wages': '4500.00',
  'allocated_paid_amount': '2500.00',
  'cash_paid_in_period': '4000.00',
  'agreed_wages': '4500.00',
  'assigned_workers': 2,
  'worked_workers': 2,
  'assignments': 2,
  'confirmed_assignments': 2,
  'average_earned_wage': '2250.00',
};

Object workforceData(RequestOptions request) {
  final params = request.queryParameters;
  final path = request.path;
  final worker = {...fixtures.workerJson(), 'address': 'Green Street'};
  if (path == '/workers') return [worker];
  if (path == '/events/12/workers') return fixtures.workerSummaryJson();
  final period = params['period'];
  final metrics = {
    ...reportMetrics(),
    if (period == 'last_month') ...{
      'earned_wages': '2000.00',
      'agreed_wages': '2000.00',
      'allocated_paid_amount': '1500.00',
      'cash_paid_in_period': '0.00',
      'outstanding_amount': '500.00',
      'average_earned_wage': '2000.00',
      'highest_earned_wage': '2000.00',
      'oldest_outstanding_date': '2026-11-30',
    },
    if (period == 'all_time') ...{
      'earned_wages': '5000.00',
      'agreed_wages': '5000.00',
      'allocated_paid_amount': '2500.00',
      'outstanding_amount': '2500.00',
      'worked_events': 2,
      'assigned_events': 2,
      'assignments': 2,
      'confirmed_assignments': 2,
      'average_earned_wage': '2500.00',
      'partial_assignments': 2,
      'oldest_outstanding_date': '2026-11-30',
    },
  };
  final range = {
    'period': period,
    'from': params['from'] ?? '2026-12-01',
    'to': params['to'] ?? '2026-12-31',
    if (period == 'last_month') ...{'from': '2026-11-01', 'to': '2026-11-30'},
    if (period == 'all_time') ...{'from': null, 'to': null},
  };
  if (path.endsWith('/summary')) {
    return {
      ...summaryFixture(),
      ...range,
      if (period == 'last_month') ...{...metrics, 'wage_cost': '2000.00'},
      if (path.contains('/1/')) ...{
        ...metrics,
        'worker': worker,
        'wage_cost': metrics['earned_wages'],
      } else if (period == 'all_time') ...{
        'earned_wages': '6500.00',
        'wage_cost': '7700.00',
        'allocated_paid_amount': '4000.00',
        'outstanding_amount': '2500.00',
        'worked_events': 2,
        'assigned_events': 3,
        'agreed_wages': '7700.00',
        'assignments': 4,
        'confirmed_assignments': 3,
        'unconfirmed_assignments': 1,
        'unconfirmed_agreed_wages': '1200.00',
        'assigned_workers': 3,
        'average_earned_wage': '2166.67',
        'partial_assignments': 2,
        'oldest_outstanding_date': '2026-11-30',
      },
    };
  }
  if (path.endsWith('/earnings')) {
    return {
      ...range,
      'interval': 'month',
      'items': [
        {
          'start': '2026-12-01',
          'earned_wages': '3000.00',
          'cash_paid_in_period': '2500.00',
        },
      ],
    };
  }
  final item = switch (path.split('/').last) {
    'events' => {
      ...fixtures.eventWorkerJson(),
      'event_title': 'Reception',
      'event_date': '2026-12-01',
      'venue': 'Hall',
      'event_status': 'completed',
      'last_activity_at': fixtures.testTimestamp,
    },
    'payments' => {
      ...fixtures.workerPaymentJson(),
      'event_title': 'Reception',
      'event_id': 12,
    },
    _ => {
      'latest_event_title': 'Reception',
      'latest_event_date': '2026-12-01',
      'latest_event_cost': '3000.00',
      ...metrics,
      'worker': worker,
      if (path.endsWith('/rankings')) 'rank': 1,
    },
  };
  final items = [
    if (params['search'] != 'absent' && params['filter'] != 'inactive') item,
  ];
  return {
    ...range,
    'items': items,
    'pagination': {
      'page': params['page'],
      'page_size': params['page_size'],
      'total': items.length,
      'total_pages': items.length,
    },
  };
}
