import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/errors/app_error.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/features/dashboard/controllers/dashboard_controller.dart';
import 'package:sadguru_catering/features/dashboard/models/analytics.dart';
import 'package:sadguru_catering/features/dashboard/models/dashboard_period.dart';
import 'package:sadguru_catering/features/dashboard/services/dashboard_service.dart';

import '../../support/test_api_client.dart';

void main() {
  test('loads independently, serializes date filters and refreshes only affected sections', () async {
    final calls = <RequestOptions>[];
    final controller = DashboardController(
      DashboardService(
        createTestApiClient(includeTestEvent: true, onRequest: calls.add),
      ),
      clock: () => DateTime.utc(2026, 12, 31, 18, 30),
    );
    addTearDown(controller.dispose);
    await Future.wait([controller.load(), controller.load()]);
    expect(calls, hasLength(5));
    expect(controller.operations.data!.total, 1);
    expect(controller.operations.data!.events.single.serving, 9);
    expect(controller.workforce.data!.allocated.formatted, '₹3,200.00');
    expect(
      controller.financial.data!.current.amounts[Metric.profit]!.formatted,
      '₹42,800.00',
    );
    expect(
      controller.performance.data!.change!.percentages[Metric.profit],
      isNull,
    );
    expect(
      calls
          .singleWhere((r) => r.path.endsWith('/calendar'))
          .queryParameters['from'],
      '2027-01-01',
    );
    expect(
      calls.where((r) => r.queryParameters['period'] == 'this_month'),
      hasLength(3),
    );
    calls.clear();
    await controller.selectFinancialPeriod((
      period: FinancialPeriod.custom,
      custom: (from: '2026-12-01', to: '2026-12-24'),
    ));
    expect(calls.single.queryParameters, {
      'basis': 'event',
      'period': 'custom',
      'from': '2026-12-01',
      'to': '2026-12-24',
    });
    await controller.selectComparison(Comparison.yoy);
    expect(calls.last.queryParameters['compare'], 'yoy');
    await controller.selectBasis(Basis.transaction);
    expect(
      calls.where((q) => q.queryParameters['basis'] == 'transaction'),
      hasLength(2),
    );
    await controller.selectComparison(Comparison.wow);
    expect(calls.last.queryParameters, {
      'basis': 'transaction',
      'compare': 'wow',
      'period': 'this_week',
    });
    await controller.selectWorkforcePeriod((
      period: FinancialPeriod.financialYear,
      custom: null,
    ));
    expect(calls.last.queryParameters, {'period': 'financial_year'});
  });

  test('section retries failed reads, retains stale values only for identical filters', () async {
    final section = DashboardSection<int>();
    addTearDown(section.dispose);
    Future<int> fail() async =>
        throw const ApiException(message: 'server', statusCode: 500);
    await section.read(1, fail);
    expect(section.data, isNull);
    expect(section.error!.type, AppErrorType.server);
    expect(section.error!.retryable, isTrue);
    await section.read(1, () async => 11);
    expect(section.data, 11);
    expect(section.error, isNull);
    await section.read(1, fail);
    expect(section.stale, isTrue);
    expect(section.data, 11);
    await section.read(2, fail);
    expect(section.data, isNull);
  });
  test('rapid filters, post-mutation read and disposal cannot resurrect stale data', () async {
    final section = DashboardSection<int>();
    final pending = Completer<int>();
    final first = section.read('a', () => pending.future);
    await section.read('b', () async => 2);
    pending.complete(1);
    await first;
    expect(section.data, 2);
    final slow = Completer<int>();
    final refresh = section.read('b', () => slow.future);
    expect(section.stale, isTrue);
    await section.read('b', () async => 4, force: true);
    slow.complete(3);
    await refresh;
    expect(section.data, 4);
    final last = section.read('b', () async => 5);
    section.dispose();
    await last;
    expect(section.data, isNull);
  });
  test(
    'currency groups exactly in Indian format with large and negative values',
    () {
      expect(
        Money('-1234567890123456789.10').formatted,
        '−₹12,34,56,78,90,12,34,56,789.10',
      );
      expect(Money('0.1').signed, '+₹0.10');
      expect(Money('0').signed, '₹0.00');
      expect(() => Money('1.345'), throwsFormatException);
    },
  );
}
