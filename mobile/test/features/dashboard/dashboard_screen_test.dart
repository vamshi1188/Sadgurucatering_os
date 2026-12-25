import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/widgets/empty_view.dart';
import 'package:sadguru_catering/features/dashboard/controllers/dashboard_controller.dart';
import 'package:sadguru_catering/features/dashboard/models/analytics.dart';
import 'package:sadguru_catering/features/dashboard/models/dashboard_period.dart';
import 'package:sadguru_catering/features/dashboard/screens/calendar_screen.dart';
import 'package:sadguru_catering/features/dashboard/screens/dashboard_screen.dart';
import 'package:sadguru_catering/features/dashboard/services/dashboard_service.dart';
import 'package:sadguru_catering/features/dashboard/widgets/trend_chart.dart';
import 'package:sadguru_catering/localization/app_localizations.dart';

import '../../support/test_api_client.dart';
import '../../support/dashboard_fixture.dart';

Widget localized(Widget screen, {String language = 'en', double scale = 1}) =>
    MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: screen),
        ),
      ),
    );

Future<void> reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      330,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void main() {
  for (final lang in ['en', 'te']) {
    testWidgets(
      'dashboard on narrow phone in $lang at large scale, including empty schedule',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 680);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = DashboardController(DashboardService(createTestApiClient()));
        addTearDown(c.dispose);
        await tester.pumpWidget(
          localized(
            DashboardScreen(
              controller: c,
              openWorkers: () {},
              openEvent: (_) async {},
              onAction: (_) {},
            ),
            language: lang,
            scale: 1.8,
          ),
        );
        await tester.pumpAndSettle();
        final l = lookupAppLocalizations(Locale(lang));
        for (final title in [
          l.dashEventProfit,
          l.dashNewEvent,
          l.totalEvents,
          l.dashSchedule,
          l.dashOpenCalendar,
          l.dashComparison,
          l.dashOpenWorkers,
        ]) {
          await reveal(tester, find.text(title));
          if (title == l.dashSchedule) {
            expect(find.byType(EmptyView), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
  testWidgets(
    'financial date, chart screen and transaction basis stay synchronized',
    (tester) async {
      final c = DashboardController(
        DashboardService(createTestApiClient(includeTestEvent: true)),
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        localized(
          DashboardScreen(
            controller: c,
            openWorkers: () {},
            openEvent: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('New Event'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('financial-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last month'));
      await tester.pumpAndSettle();
      expect(c.financialFilter.period, FinancialPeriod.lastMonth);
      await reveal(tester, find.text('Financial analytics'));
      await tester.tap(find.text('Financial analytics'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('By transaction date'));
      await tester.pumpAndSettle();
      expect(c.basis, Basis.transaction);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Financial activity'), findsOneWidget);
    },
  );
  testWidgets('interactive negative trend and exact values', (tester) async {
    final json = dashboardFixture(
      RequestOptions(path: '/dashboard/analytics'),
      includeEvent: true,
    );
    json['trend'].add({
      'date': '2026-09-21',
      'income': '0.00',
      'expenses': '50000000000000.01',
      'profit': '-50000000000000.01',
      'records': 1,
    });
    await tester.pumpWidget(
      localized(TrendChart(Analytics.fromJson(json), Basis.event)),
    );
    expect(find.text('−₹5,00,00,00,00,00,000.01'), findsOneWidget);
    final plot = find.byKey(const ValueKey('trend-plot'));
    await tester.tapAt(tester.getTopLeft(plot) + const Offset(4, 20));
    await tester.pumpAndSettle();
    expect(find.text('₹42,800.00'), findsOneWidget);
    await tester.tap(find.text('Recorded income'));
    await tester.pumpAndSettle();
    expect(find.text('₹80,000.00'), findsOneWidget);
  });
  testWidgets(
    'outside one month, date drill-down, list filters and workspace tap',
    (tester) async {
      final calls = <RequestOptions>[];
      int? opened;
      final service = DashboardService(
        createTestApiClient(includeTestEvent: true, onRequest: calls.add),
      );
      await tester.pumpWidget(
        localized(
          CalendarScreen(
            service,
            date: DateTime.utc(2026, 12, 24),
            openEvent: (id) async => opened = id,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('date-2027-01-12')));
      await tester.pumpAndSettle();
      expect(calls.last.queryParameters['from'], '2027-01-12');
      expect(calls.last.queryParameters['to'], '2027-01-12');
      await reveal(tester, find.text('Wedding Reception'));
      await tester.tap(find.text('Wedding Reception'));
      await tester.pumpAndSettle();
      expect(opened, 42);
      await tester.drag(find.byType(ListView), const Offset(0, 650));
      await tester.pumpAndSettle();
      await tester.tap(find.text('List'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All statuses'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Running'));
      await tester.pumpAndSettle();
      expect(calls.last.queryParameters['status'], 'running');
      await tester.tap(find.text('All staffing levels'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Without staff'));
      await tester.pumpAndSettle();
      expect(calls.last.queryParameters['staff'], 'unassigned');
    },
  );
}
