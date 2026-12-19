import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/features/workers/controllers/workforce_controller.dart';
import 'package:sadguru_catering/features/workers/models/worker.dart';
import 'package:sadguru_catering/features/workers/models/workforce_report.dart';
import 'package:sadguru_catering/features/workers/screens/workforce_screen.dart';
import 'package:sadguru_catering/features/workers/services/worker_service.dart';
import 'package:sadguru_catering/features/workers/services/workforce_service.dart';
import 'package:sadguru_catering/features/workers/widgets/workforce_display.dart';
import 'package:sadguru_catering/localization/app_localizations.dart';

import '../../support/test_api_client.dart';
import '../../support/workforce_fixture.dart';
import 'worker_test.dart' as fixtures;

class _Reports implements WorkforceReports {
  bool offline = false;
  final slow = Completer<ReportPage>();
  @override
  Future<WorkforceSummary> summary(WorkRange range, int? id) async {
    if (offline) throw const ApiException(message: 'Unable to connect');
    return WorkforceSummary.fromJson(summaryFixture());
  }

  @override
  Future<ReportPage> list(WorkQuery query, int page) async {
    if (query.search == 'old') return slow.future;
    return ReportPage(
      items: [
        WorkerRow.fromJson({
          ...reportMetrics(),
          'worker': {
            ...fixtures.workerJson(),
            'name': query.search,
            'id': page,
          },
        }),
      ],
      page: page,
      pages: 2,
    );
  }
}

void main() {
  test('a changed owner session cancels before any payment is sent', () async {
    var sent = false;
    final client = createTestApiClient(onRequest: (_) => sent = true);
    final service = WorkerService(client, paymentSession: () => false);
    await expectLater(
      service.recordPayment(
        assignmentId: 10,
        amount: '1.00',
        paymentDate: '2026-12-01',
        paymentMethod: WorkerPaymentMethod.cash,
        requestId: fixtures.workerPaymentJson()['request_id'],
      ),
      throwsA(isA<ApiException>()),
    );
    expect(sent, isFalse);
  });

  test('exact worker decimals, invalid response and defensive pagination', () {
    final report = WorkforceSummary.fromJson(summaryFixture());
    expect(report.metrics.cash, '4000.00');
    expect(report.metrics.allocated, '2500.00');
    expect(inr('1234567890123456.09'), '₹1,23,45,67,89,01,23,456.09');
    for (final amount in [null, 45.5, '1', '1.234', '-1.00']) {
      expect(
        () =>
            WageMetrics.fromJson({...reportMetrics(), 'earned_wages': amount}),
        throwsFormatException,
      );
    }
    expect(
      () => ReportPage.fromJson({
        'items': [],
        'pagination': {
          'page': 0,
          'page_size': 10,
          'total': 0,
          'total_pages': 0,
        },
      }, WorkerRow.fromJson),
      throwsFormatException,
    );
    expect(
      () => EarningsBucket.fromJson({
        'start': '2026-02-29',
        'earned_wages': '0.00',
        'cash_paid_in_period': '0.00',
      }),
      throwsFormatException,
    );
  });

  test('custom dates, metric, search, paging and profile API paths', () async {
    final paths = <String>[];
    final params = <Json>[];
    final api = createTestApiClient(
      onRequest: (o) {
        paths.add(o.path);
        params.add(o.queryParameters);
      },
    );
    final service = WorkforceService(api);
    final c = WorkforceController(service);
    await c.changePeriod((
      period: WorkPeriod.custom,
      from: '2026-11-30',
      to: '2026-12-01',
    ));
    await c.refine(search: ' Cook ', filter: 'active', sort: 'allocated');
    expect(paths.last, '/workers/directory');
    expect(params.last, {
      'period': 'custom',
      'from': '2026-11-30',
      'to': '2026-12-01',
      'search': 'Cook',
      'sort': 'allocated',
      'filter': 'active',
      'page': 1,
      'page_size': 20,
    });
    await c.select(WorkSection.rankings);
    await c.refine(sort: 'cash', top: 5);
    expect(paths.last, '/workers/rankings');
    expect(params.last['page_size'], 5);
    final profile = WorkerProfileController(
      service,
      1,
      c.range,
      outstanding: true,
    );
    await profile.refresh();
    expect(params.last['filter'], 'outstanding');
    await profile.select(WorkSection.payments);
    expect(
      (profile.result!.items.single as WorkPayment).payment.requestId,
      fixtures.workerPaymentJson()['request_id'],
    );
    await profile.select(WorkSection.earnings);
    expect(
      paths,
      containsAll([
        '/workers/1/summary',
        '/workers/1/events',
        '/workers/1/payments',
        '/workers/1/earnings',
      ]),
    );
    expect(profile.error, isNull);
  });

  test('last search wins, pagination appends and stale data survives a failed refresh', () async {
    final service = _Reports();
    final c = WorkforceController(service);
    final old = c.refine(search: 'old');
    expect(c.loading, isTrue);
    await c.refine(search: 'new');
    service.slow.complete(ReportPage(items: [], page: 1, pages: 0));
    await old;
    expect((c.result!.items.first as WorkerRow).worker.name, 'new');
    await c.loadMore();
    expect(c.result!.items, hasLength(2));
    expect(c.more, isFalse);
    service.offline = true;
    await c.refresh();
    expect(c.stale, isTrue);
    expect(c.summary!.metrics.cash, '4000.00');
    expect(c.result!.items, hasLength(2));
    await c.changePeriod(periodRange(WorkPeriod.lastYear));
    expect(c.summary, isNull);
    expect(c.result, isNull);
    expect(c.error, isNotNull);
  });

  test('dispose during loading never publishes', () async {
    final service = _Reports();
    final c = WorkforceController(service);
    final pending = c.refine(search: 'old');
    c.dispose();
    service.slow.complete(ReportPage(items: [], page: 1, pages: 0));
    await pending;
    expect(c.result, isNull);
  });

  Future<void> render(
    WidgetTester tester,
    WorkforceController c, {
    String lang = 'en',
    double width = 420,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 760);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: WorkforceScreen(
            controller: c,
            workers: WorkerService(createTestApiClient()),
            openEvent: (_) async {},
            recovery: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, String label) async {
    final finder = find.text(label).first;
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        260,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('one date filter drives the earnings list and cash total', (
    tester,
  ) async {
    final c = WorkforceController(WorkforceService(createTestApiClient()));
    await render(tester, c);
    expect(c.sort, 'earned');
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(
      find.textContaining('Latest assignment · Reception'),
      findsOneWidget,
    );
    expect(find.byType(WageBar), findsOneWidget);
    for (final next in [
      WorkPeriod.today,
      WorkPeriod.thisWeek,
      WorkPeriod.thisYear,
      WorkPeriod.thisMonth,
    ]) {
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        periodNames(lookupAppLocalizations(const Locale('en')))[next]!,
      );
      expect(c.query.range.period, next);
      expect(c.query.sort, 'earned');
      expect(c.error, isNull);
    }
  });

  testWidgets(
    'dashboard periods, directory, ranking and outstanding drill-down',
    (tester) async {
      final c = WorkforceController(WorkforceService(createTestApiClient()));
      await render(tester, c);
      expect(find.text('₹4,500.00'), findsWidgets);
      expect(find.text('₹4,000.00'), findsWidgets);
      expect(find.text('₹2,000.00'), findsWidgets);
      await tapVisible(tester, 'This Month');
      await tapVisible(tester, 'More options');
      await tapVisible(tester, 'Last month');
      expect(find.text('₹2,000.00'), findsWidgets);
      expect(find.text('Paid to workers'), findsOneWidget);
      expect(find.text('₹500.00'), findsWidgets);
      expect(find.text('₹0.00'), findsWidgets);
      await tapVisible(tester, 'Last month');
      await tapVisible(tester, 'All Time');
      expect(find.text('₹6,500.00'), findsWidgets);
      expect(find.byTooltip('Add worker'), findsNothing);
      await tapVisible(tester, 'All Time');
      await tapVisible(tester, 'Reports');
      await tapVisible(tester, 'Top workers');
      expect(c.section, WorkSection.rankings);
      await tapVisible(tester, 'Rank 1 · Ramesh');
      expect(find.text('Worker profile'), findsOneWidget);
      expect(find.text('Green Street'), findsOneWidget);
      expect(find.text('Lifetime earnings'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.byTooltip('Edit worker'), findsNothing);
      expect(find.text('₹5,000.00'), findsWidgets);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      await tapVisible(tester, 'All Time');
      await tapVisible(tester, 'Reports');
      await tapVisible(tester, 'Outstanding wages');
      expect(c.section, WorkSection.outstanding);
      await tapVisible(tester, 'View unpaid assignments');
      expect(find.text('Reception · #12'), findsOneWidget);
      expect(find.text('Record payment'), findsNothing);
      await tapVisible(tester, 'Payment history');
      expect(find.text('₹500.00'), findsOneWidget);
      await tapVisible(tester, 'Earnings trends');
      expect(find.text('₹3,000.00'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('directory search and filters can return an empty list', (
    tester,
  ) async {
    final c = WorkforceController(WorkforceService(createTestApiClient()));
    await render(tester, c);
    await tapVisible(tester, 'This Month');
    await tapVisible(tester, 'More options');
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'absent');
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pumpAndSettle();
    expect(c.search, 'absent');
    expect(c.result!.items, isEmpty);

    await tapVisible(tester, 'All');
    await tapVisible(tester, 'Inactive');
    expect(c.filter, 'inactive');
    await tapVisible(tester, 'Close');
    await tester.drag(find.byType(ListView), const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.text('No matching records for this period'), findsOneWidget);
  });

  testWidgets('loading, localized network errors, retry and stale warnings', (
    tester,
  ) async {
    final service = _Reports()..offline = true;
    final c = WorkforceController(service);
    await render(tester, c);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('₹0.00'), findsNothing);
    service.offline = false;
    await tapVisible(tester, 'Retry');
    service.offline = true;
    await c.refresh();
    await tester.pumpAndSettle();
    expect(find.textContaining('out of date'), findsOneWidget);
    service.offline = false;
    final request = c.refine(search: 'old');
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    service.slow.complete(ReportPage(items: [], page: 1, pages: 0));
    await request;
    await tester.pumpAndSettle();
  });

  for (final lang in ['en', 'te']) {
    testWidgets('320px $lang reports fit the screen', (tester) async {
      final service = WorkforceService(createTestApiClient());
      final c = WorkforceController(service);
      await render(tester, c, lang: lang, width: 320);
      expect(find.text(lang == 'te' ? 'సిబ్బంది' : 'Workers'), findsOneWidget);
      for (final section in [
        WorkSection.directory,
        WorkSection.outstanding,
        WorkSection.rankings,
        WorkSection.activity,
        WorkSection.earnings,
      ]) {
        final selection = c.select(section);
        await tester.pumpAndSettle();
        await selection;
        await tester.drag(find.byType(ListView), const Offset(0, -1100));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(ListView), const Offset(0, 1400));
        await tester.pumpAndSettle();
      }
    });
  }
}
