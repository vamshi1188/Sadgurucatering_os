import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';
import 'package:sadguru_catering/app/sadguru_app.dart';
import 'package:sadguru_catering/config/app_config.dart';
import 'package:sadguru_catering/config/environment.dart';
import 'package:sadguru_catering/core/network/api_client.dart';
import 'package:sadguru_catering/features/dashboard/services/dashboard_date_range_service.dart';
import 'package:sadguru_catering/features/events/services/event_service.dart';
import 'package:sadguru_catering/features/events/screens/event_details_screen.dart';
import 'package:sadguru_catering/features/income/services/income_service.dart';
import 'package:sadguru_catering/features/finance/owners/ledger.dart';
import 'package:sadguru_catering/features/finance/owners/statement_export.dart';
import 'package:sadguru_catering/features/workers/models/worker.dart';
import 'package:sadguru_catering/features/workers/models/workforce_report.dart'
    show periodRange, WorkPeriod;
import 'package:sadguru_catering/features/workers/services/worker_service.dart';
import 'package:sadguru_catering/features/workers/widgets/serving_group_card.dart';
import 'package:sadguru_catering/localization/app_localizations.dart';

// Only against a fresh, disposable database through a local USB reverse tunnel.
// The caller supplies one-use test credentials outside of the repository.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('API_BASE_URL');
  const owner = String.fromEnvironment('QA_OWNER');
  const supervisor = String.fromEnvironment('QA_SUPERVISOR');
  testWidgets(
    'Android owner and supervisor, event, payroll, claims and calendar',
    (tester) async {
      final uri = Uri.parse(url);
      if (uri.host != '127.0.0.1' ||
          uri.scheme != 'http' ||
          owner.isEmpty ||
          supervisor.isEmpty ||
          const String.fromEnvironment('APP_ENV') != 'development') {
        fail('Supply the isolated QA configuration');
      }
      final api = await ApiClient.create(baseUrl: url);
      await tester.pumpWidget(
        SadguruApp(
          config: const AppConfig(
            environment: AppEnvironment.development,
            apiBaseUrl: url,
          ),
          apiClient: api,
        ),
      );
      Future<void> settle() async {
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle(
          const Duration(milliseconds: 80),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 12),
        );
      }

      Future<void> tap(Finder f) async {
        FocusManager.instance.primaryFocus?.unfocus();
        await settle();
        final target = f.last;
        if (f.evaluate().isEmpty) {
          fail('Missing control $f');
        }
        await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
        await settle();
        await tester.tap(target);
        await settle();
      }

      Future<void> label(String title) => tap(find.text(title));
      Future<void> enter(int i, String value) async {
        final field = find.byType(TextFormField).at(i);
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
        await tester.pump();
      }

      Future<void> login(String name, String password) async {
        await enter(0, name);
        await enter(1, password);
        await label('Login');
        expect(find.byType(NavigationBar), findsOneWidget);
      }

      Future<void> shot(String name) async {
        debugPrint('QA_SCREEN $name');
        await tester.pump(const Duration(milliseconds: 800));
      }

      Future<Json> read(String path) => api.get<Json>(path).then((r) => r.data);
      Future<void> checkClaims(String me, String dad, String total) async {
        for (final pair in {'me': me, 'dad': dad, '': total}.entries) {
          final result = await OwnerStatement.fetch(api, {
            if (pair.key != '') 'payer': pair.key,
          });
          expect(result.summary['current'], pair.value);
        }
      }

      await settle();
      if (find.byIcon(Icons.logout).evaluate().isNotEmpty) {
        await tap(find.byIcon(Icons.logout));
      }
      await login('admin', owner);
      final events = EventService(api);
      expect(
        await events.getEvents(),
        isEmpty,
        reason: 'Requires fresh QA database',
      );
      const title = 'Garden reception';
      await label('New Event');
      await enter(0, title);
      await tap(find.byType(TextFormField).at(1));
      await label('OK');
      await enter(2, 'Lotus Hall');
      await enter(3, '240');
      await tap(find.widgetWithText(ElevatedButton, 'Create Event'));
      expect(find.byType(EventWorkspaceScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final event = (await events.getEvents()).single;
      expect(event.eventDate, dayKey(indiaToday()));
      Future<void> entry(
        String action,
        String description,
        String amount, [
        String? payer,
      ]) async {
        await label(action);
        await label(title);
        await enter(0, description);
        await enter(1, amount);
        if (payer != null) await label(payer);
        final recovery = api.financeRecovery;
        debugPrint(
          'QA_FINANCE before $action: '
          'ready=${recovery?.ready} '
          'busy=${recovery?.busy} '
          'failed=${recovery?.failed} '
          'pending=${recovery?.pending != null} '
          'active=${recovery?.active}',
        );
        await label('Save');
        debugPrint(
          'QA_FINANCE after $action: '
          'ready=${recovery?.ready} '
          'busy=${recovery?.busy} '
          'failed=${recovery?.failed} '
          'pending=${recovery?.pending != null} '
          'active=${recovery?.active}',
        );
        expect(
          find.byType(NavigationBar),
          findsOneWidget,
          reason: '$action should return to the dashboard',
        );
      }

      await entry('Add Income', 'Event income', '80000');
      await entry('Add Expense', 'Groceries', '10000', 'Me');
      await entry('Add Expense', 'Supplies', '15000', 'Dad');
      await checkClaims('10000.00', '15000.00', '25000.00');
      final workers = WorkerService(api);
      final worker = await workers.createWorker(name: 'QA Cook');
      final assignment = await workers.assignWorker(
        eventId: event.id,
        workerId: worker.id,
        workRole: 'Cook',
        agreedWage: '5000',
      );
      await workers.updateEventWorker(
        assignmentId: assignment.id,
        workRole: 'Cook',
        agreedWage: '5000',
        earnedWage: '5000',
      );
      await label('Pay Worker');
      await label(title);
      await label('Add serving staff');
      final groupForm = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(groupForm.first, '9');
      await tester.enterText(groupForm.last, '800');
      await label('Save');
      expect((await workers.serving.group(event.id))!.cost, '7200.00');
      await label('Confirm wages');
      await label('Confirm wages');
      final group = (await workers.serving.group(event.id))!;
      expect(group.confirmed, isTrue);
      Future<void> profit() async {
        final financials = await read('/events/${event.id}/financials');
        expect(financials['total_expenses'], '37200.00');
        expect(financials['profit'], '42800.00');
        expect(
          (await read('/dashboard/analytics'))['current']['profit'],
          '42800.00',
        );
        expect(
          (await read('/finance/summary?basis=event'))['profit'],
          '42800.00',
        );
      }

      await profit();
      await shot('serving');
      await tap(
        find.descendant(
          of: find.byType(ServingGroupCard),
          matching: find.text('Record payment'),
        ),
      );
      await enter(0, '3200');
      await tap(find.byType(DropdownButtonFormField<String>));
      await label('Me');
      await tap(
        find
            .descendant(
              of: find.byType(Scrollable),
              matching: find.text('Record payment'),
            )
            .last,
      );
      await tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Record payment'),
        ),
      );
      expect((await workers.serving.group(event.id))!.pending, '4000.00');
      await checkClaims('13200.00', '15000.00', '28200.00');
      await tester.pageBack();
      await settle();
      await tap(find.byType(NavigationDestination).at(3));
      await label('Owner settlements');
      await shot('claims');
      await tap(find.widgetWithText(ChoiceChip, 'Me'));
      await tap(find.text('Record reimbursement').first);
      await enter(0, '5000');
      await tap(find.widgetWithText(FilledButton, 'Record reimbursement'));
      await label('Save');
      await checkClaims('8200.00', '15000.00', '23200.00');
      await profit();
      final statement = await OwnerStatement.fetch(api, {});
      final te = await AppLocalizations.delegate.load(const Locale('te'));
      final table = statementTable(te, statement, te.ownerCombined, te.allTime);
      expect(statementCsv(table), contains('23200.00'));
      final pdf = await const MethodChannel('sadguru/owner_statements')
          .invokeMethod<Uint8List>('render', table);
      expect(String.fromCharCodes(pdf!.take(4)), '%PDF');
      for (final sort in ['headcount', 'wages', 'outstanding', 'rate']) {
        final report = await workers.serving.report(
          endpoint: '/serving/report',
          page: 1,
          sort: sort,
          range: periodRange(WorkPeriod.allTime),
        );
        expect(report['outstanding'], '4000.00');
        expect(report['items'].single['event_id'], event.id);
      }
      await tester.pageBack();
      await settle();
      await tap(find.byType(NavigationDestination).first);
      expect(find.text('₹42,800.00'), findsWidgets);
      await shot('dashboard');
      await tap(find.byIcon(Icons.language));
      await label('తెలుగు');
      expect(find.text(te.dashNewEvent), findsOneWidget);
      await shot('telugu');
      await tap(find.byIcon(Icons.language));
      await label('English');
      await tester.scrollUntilVisible(
        find.text('Open calendar'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await label('Open calendar');
      await tap(find.byTooltip('Next month'));
      await tap(find.byTooltip('Previous month'));
      await tap(find.byKey(ValueKey('date-${event.eventDate}')));
      await label('All statuses');
      await label('Upcoming');
      await label('All staffing levels');
      await label('With staff');
      expect(find.text(title), findsOneWidget);
      await shot('calendar');
      await label(title);
      expect(find.byType(EventWorkspaceScreen), findsOneWidget);
      await tester.pageBack();
      await settle();
      await tester.pageBack();
      await settle();
      for (final serving in [false, true]) {
        await workers.recordPayment(
          assignmentId: serving ? group.id : assignment.id,
          amount: serving ? '4000' : '5000',
          paymentDate: event.eventDate,
          paymentMethod: WorkerPaymentMethod.cash,
          requestId: const Uuid().v4(),
          serving: serving,
          payer: serving ? null : 'dad',
        );
      }
      expect((await read('/dashboard/workforce'))['outstanding'], '0.00');
      await checkClaims('8200.00', '20000.00', '28200.00');
      await profit();

      // Exercise Events V2 with both protected history and a disposable booking.
      await tap(find.byType(NavigationDestination).at(1));
      await tester.enterText(find.byType(TextField), title);
      await settle();
      await tap(find.byTooltip('Manage $title'));
      await label('Start Event');
      await label('Start Event');
      await label(title);
      Future<void> transition(String action, String target) async {
        await label(action);
        await label(action);
        expect((await events.getEvent(event.id)).status.value, target);
      }

      await transition('Complete Event', 'completed');
      await label('Edit Event');
      await enter(2, 'Updated venue');
      await enter(3, '0');
      await label('Save Changes');
      final edited = await events.getEvent(event.id);
      expect(edited.guestCount, 0);
      expect(edited.venue, 'Updated venue');
      expect(edited.status.value, 'completed');
      await transition('Reopen Event', 'running');
      await transition('Complete Event', 'completed');
      await transition('Reopen Event', 'running');
      await transition('Move Back to Upcoming', 'upcoming');
      await profit();
      await tap(find.byTooltip('Manage $title'));
      await label('Delete Event');
      await label('Delete Event');
      expect(
        find.textContaining('financial records or worker history'),
        findsOneWidget,
      );
      expect((await events.getEvent(event.id)).venue, 'Updated venue');
      await tester.pageBack();
      await settle();
      expect(find.text('Updated venue'), findsOneWidget);
      await tap(find.byTooltip('Clear search'));
      await label('Create Event');
      await enter(0, 'Disposable booking');
      await tap(find.byType(TextFormField).at(1));
      await label('OK');
      await enter(2, 'Test venue');
      await enter(3, '1');
      await tap(find.widgetWithText(ElevatedButton, 'Create Event'));
      await tap(find.byTooltip('Manage Disposable booking'));
      await label('Delete Event');
      await label('Delete Event');
      expect(find.byType(EventWorkspaceScreen), findsNothing);
      expect(
        (await events.getEvents()).where(
          (e) => e.title == 'Disposable booking',
        ),
        isEmpty,
      );
      await shot('events-v2');
      await checkHistory(api);
      await tap(find.byIcon(Icons.logout));
      await login('qa_supervisor', supervisor);
      expect(find.text('New Event'), findsNothing);
      await tap(find.byType(NavigationDestination).at(3));
      expect(find.text('Owner settlements'), findsNothing);
      await tap(find.byIcon(Icons.logout));
      expect(find.text('Login'), findsOneWidget);
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

// Add historical controls only after the clean-balance assertions. Each
// comparison is checked against the dated fixture, including overlapping weeks.
Future<void> checkHistory(ApiClient api) async {
  final today = indiaToday();
  final first = DateTime.utc(today.year, today.month);
  final previousMonth = DateTime.utc(today.year, today.month - 1);
  final previousYear = DateTime.utc(today.year - 1, today.month);
  final monday = today.subtract(Duration(days: today.weekday - 1));
  final week = monday.subtract(const Duration(days: 7));
  final controls = [
    (today, 80000, 37200),
    (week, 300, 0),
    (previousMonth, 1200, 100),
    (previousYear, 1700, 0),
  ];
  for (final row in controls.skip(1)) {
    final historical = await EventService(api).createEvent(
      title: 'Historical QA',
      eventDate: dayKey(row.$1),
      venue: 'QA',
      guestCount: 20,
    );
    await IncomeService(api).createIncome(
      eventId: historical.id,
      description: 'Fixture',
      amount: row.$2.toString(),
    );
    if (row.$3 > 0) {
      await api.post<Json>(
        '/owners/expenses',
        data: {
          'event_id': historical.id,
          'description': 'Carry forward',
          'amount': '100',
          'payer': 'dad',
          'expense_date': dayKey(previousMonth),
          'payment_method': 'cash',
          'request_id': const Uuid().v4(),
        },
      );
    }
  }
  final prior = await OwnerStatement.fetch(api, {
    'from': dayKey(previousMonth),
    'to': dayKey(first.subtract(const Duration(days: 1))),
  });
  final now = await OwnerStatement.fetch(api, {
    'from': dayKey(first),
    'to': dayKey(today),
  });
  expect(prior.summary['closing'], '100.00');
  expect(now.summary['opening'], prior.summary['closing']);
  expect(now.summary['closing'], '28300.00');
  for (final option in {
    'wow': week,
    'mom': previousMonth,
    'yoy': previousYear,
  }.entries) {
    final report = (await api.get<Json>(
      '/dashboard/analytics',
      queryParameters: {'compare': option.key},
    )).data;
    expect(report['previous']['from'], dayKey(option.value));
    for (final side in ['previous', 'current']) {
      final period = report[side] as Json;
      final start = DateTime.parse('${period['from']}T00:00:00Z');
      final end = DateTime.parse('${period['to']}T00:00:00Z');
      final rows = controls.where(
        (r) => !r.$1.isBefore(start) && !r.$1.isAfter(end),
      );
      final income = rows.fold<int>(0, (v, r) => v + r.$2);
      final cost = rows.fold<int>(0, (v, r) => v + r.$3);
      expect(period['income'], '$income.00');
      expect(period['expenses'], '$cost.00');
      expect(period['profit'], '${income - cost}.00');
    }
  }
}
