import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/network/api_client.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/features/workers/controllers/event_worker_controller.dart';
import 'package:sadguru_catering/features/workers/controllers/payment_recovery.dart';
import 'package:sadguru_catering/features/workers/controllers/workforce_controller.dart';
import 'package:sadguru_catering/features/workers/models/serving.dart';
import 'package:sadguru_catering/features/workers/models/worker.dart';
import 'package:sadguru_catering/features/workers/models/workforce_report.dart';
import 'package:sadguru_catering/features/workers/screens/event_workers_screen.dart';
import 'package:sadguru_catering/features/workers/screens/workforce_screen.dart';
import 'package:sadguru_catering/features/workers/services/worker_service.dart';
import 'package:sadguru_catering/features/workers/services/workforce_service.dart';
import 'package:sadguru_catering/features/workers/widgets/serving_reports.dart';
import 'package:sadguru_catering/localization/app_localizations.dart';

import '../../support/dashboard_fixture.dart';
import '../../support/workforce_fixture.dart';
import 'worker_test.dart' as fixtures;

const group = {
  'id': 10,
  'event_id': 12,
  'headcount': 9,
  'wage_per_person': '800.00',
  'wage_cost': '7200.00',
  'confirmed': false,
  'pending_amount': null,
  'paid_amount': '0.00',
  'version': 1,
};

class _Backend {
  _Backend() {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          final data = _send(request);
          if (timeout && request.method == 'POST') {
            handler.reject(
              DioException(
                requestOptions: request,
                type: DioExceptionType.receiveTimeout,
              ),
            );
            return;
          }
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {'data': data},
            ),
          );
        },
      ),
    );
    client = ApiClient(baseUrl: 'http://test.invalid', dio: dio);
    workers = WorkerService(client);
  }
  late ApiClient client;
  late WorkerService workers;
  final requests = <RequestOptions>[];
  Json? current, payment;
  bool timeout = false;
  Object _send(RequestOptions r) {
    if (r.path == '/events/12/workers') return fixtures.workerSummaryJson();
    if (r.path == '/events/12/serving') {
      if (r.method == 'POST') {
        expect(r.data, {'headcount': 9, 'wage_per_person': '800'});
        return current = {...group};
      }
      return {'group': current};
    }
    if (r.path == '/serving/10/confirm') {
      expect(r.data, {'version': 1});
      return current = {
        ...group,
        'confirmed': true,
        'pending_amount': '7200.00',
        'version': 2,
      };
    }
    if (r.path == '/serving/10/payments') {
      if (r.method == 'GET') {
        return {
          'items': [?payment],
          'pagination': {'page': 1, 'total_pages': 1},
        };
      }
      current = {
        ...group,
        'confirmed': true,
        'paid_amount': '3200.00',
        'pending_amount': '4000.00',
        'version': 2,
      };
      return payment = {
        ...r.data,
        'group_id': 10,
        'amount': '3200.00',
        'recorded_by': 1,
        'created_at': fixtures.testTimestamp,
        'id': 30,
      };
    }
    if (r.path == '/dashboard/workforce') {
      return dashboardFixture(r, includeEvent: true);
    }
    if (r.path == '/serving/payments') {
      return {
        'period': 'custom',
        'from': '2026-12-01',
        'to': '2026-12-31',
        'items': [
          {
            'group_id': 10,
            'event_id': 12,
            'event_title': 'Test wedding',
            'id': 30,
            'payment_date': '2026-12-18',
            'payment_method': 'upi',
            'payment_reference': 'Receipt 101',
            'request_id': 'ef83b81d-f60a-4429-8bd9-3bfc89a19af3',
            'amount': '3200.00',
            'recorded_by': 1,
            'created_at': fixtures.testTimestamp,
          },
        ],
        'pagination': {
          'page': 1,
          'page_size': 20,
          'total': 1,
          'total_pages': 1,
        },
      };
    }
    if (r.path == '/serving/report') {
      return {
        'events': 1,
        'assignments': 9,
        'unconfirmed': 9,
        'estimated': '7200.00',
        'confirmed': '0.00',
        'allocated': '0.00',
        'outstanding': '0.00',
        'paid_in_period': '0.00',
        'average': '800.00',
        'interval': 'day',
        'trend': [
          {'start': '2026-12-01', 'confirmed': '0.00', 'estimated': '7200.00'},
        ],
        'items': [
          {...group, 'event_title': 'Test wedding', 'event_date': '2026-12-01'},
        ],
        'pagination': {'page': 1, 'total_pages': 1},
      };
    }
    return workforceData(r);
  }

  PaymentRecovery recovery() => PaymentRecovery(
    environment: 'test',
    userId: 1,
    service: workers,
    isCurrent: () => true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('sadguru/worker_payments');
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    messenger.setMockMethodCallHandler(channel, (call) async => true);
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'headcount and rate multiply in integer paise within NUMERIC limits',
    () {
      expect(servingTotal('9', '800'), '7200.00');
      expect(servingTotal('7', '0.03'), '0.21');
      for (final invalid in [
        ('0', '1'),
        ('100001', '1'),
        ('1', '0.001'),
        ('2', '9999999999.99'),
      ]) {
        expect(servingTotal(invalid.$1, invalid.$2), isNull);
      }
      expect(
        () => ServingGroup.fromJson({...group, 'wage_cost': '7199.99'}),
        throwsFormatException,
      );
    },
  );

  test('timed out personal serving payment recovers by group and UUID without resubmitting', () async {
    final api = _Backend()..timeout = true;
    final first = api.recovery();
    await first.restore();
    const intent = PendingWorkerPayment(
      assignmentId: 10,
      serving: true,
      payer: 'me',
      requestId: 'ef83b81d-f60a-4429-8bd9-3bfc89a19af3',
      amount: '3200',
      paymentMethod: WorkerPaymentMethod.upi,
      paymentDate: '2026-12-18',
    );
    await expectLater(
      first.record(intent, retry: false),
      throwsA(isA<ApiException>()),
    );
    expect(first.pending?.payer, 'me');
    expect(
      PendingWorkerPayment.decode(first.pending!.encode()).serving,
      isTrue,
    );
    expect(
      intent.matches(WorkerPayment.fromJson({...api.payment!, 'payer': 'dad'})),
      isFalse,
    );
    first.dispose();
    final recovered = api.recovery();
    await recovered.restore();
    expect(api.requests.last.path, '/serving/10/payments');
    expect(api.requests.last.queryParameters['request_id'], intent.requestId);
    expect(recovered.pending, isNull);
    expect(api.requests.where((r) => r.method == 'POST'), hasLength(1));
  });

  Future<void> render(
    WidgetTester tester,
    Widget child, {
    String lang = 'en',
    double width = 420,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 860);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'owner adds group, confirms, explicitly attributes and records partial payment',
    (tester) async {
      final api = _Backend();
      final recovery = api.recovery();
      await recovery.restore();
      final c = EventWorkerController(
        eventId: 12,
        service: api.workers,
        recovery: recovery,
      );
      await render(tester, EventWorkersScreen(controller: c, canEdit: true));
      await tap(tester, find.text('Add serving staff'));
      await tester.enterText(find.byType(TextFormField).first, '9');
      await tester.enterText(find.byType(TextFormField).last, '800');
      await tester.pumpAndSettle();
      expect(find.text('₹7,200.00'), findsOneWidget);
      await tap(tester, find.text('Save'));
      expect(find.text('₹8,700.00'), findsOneWidget);
      await tap(tester, find.text('Confirm wages'));
      await tap(
        tester,
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Confirm wages'),
            )
            .last,
      );
      await tap(tester, find.text('Record payment'));
      await tester.enterText(find.byType(TextFormField).first, '3200');
      await tap(tester, find.text('Record payment'));
      expect(find.text('Select who paid'), findsOneWidget);
      await tap(tester, find.byType(DropdownButtonFormField<String>));
      await tap(tester, find.text('Me').last);
      await tap(tester, find.text('Record payment'));
      await tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Record payment'),
        ),
      );
      expect(api.payment?['payer'], 'me');
      expect(c.group?.pending, '4000.00');
      expect(recovery.pending, isNull);
      expect(find.text('₹5,000.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final lang in ['en', 'te']) {
    testWidgets(
      'supervisor sees totals and no serving changes at 320px in $lang',
      (tester) async {
        final api = _Backend()..current = {...group};
        final c = EventWorkerController(eventId: 12, service: api.workers);
        await render(
          tester,
          EventWorkersScreen(controller: c, canEdit: false),
          lang: lang,
          width: 320,
        );
        final labels = lookupAppLocalizations(Locale(lang));
        expect(find.text(labels.servingStaff), findsOneWidget);
        expect(find.text(labels.servingEdit), findsNothing);
        expect(find.text(labels.workConfirm), findsNothing);
        expect(find.text('₹8,700.00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'workforce category filters show distinct totals and serving rankings',
    (tester) async {
      final api = _Backend();
      final c = WorkforceController(WorkforceService(api.client));
      await render(
        tester,
        WorkforceScreen(
          controller: c,
          workers: api.workers,
          openEvent: (_) async {},
          recovery: null,
        ),
      );
      await tap(tester, find.text('Regular workers'));
      await tap(tester, find.text('Combined workforce').last);
      expect(find.text('₹12,200.00'), findsNWidgets(2));
      await tap(tester, find.text('Combined workforce'));
      await tap(tester, find.text('Serving staff').last);
      expect(find.text('₹7,200.00'), findsWidgets);
      expect(api.requests.last.queryParameters['sort'], 'date');
      await tap(tester, find.text('Event Date'));
      await tap(tester, find.text('Staff count').last);
      expect(api.requests.last.queryParameters['sort'], 'headcount');
      expect(find.textContaining('Rank 1'), findsOneWidget);
    },
  );

  testWidgets(
    'all serving event rankings, payment history and workspace use the selected dates and event',
    (tester) async {
      final api = _Backend();
      final opened = <int>[];
      await render(
        tester,
        ServingReports(
          service: api.workers.serving,
          range: (
            period: WorkPeriod.custom,
            from: '2026-12-01',
            to: '2026-12-31',
          ),
          openEvent: (id) async => opened.add(id),
        ),
      );
      final l = lookupAppLocalizations(const Locale('en'));
      await tap(tester, find.text(l.servingTrend));
      expect(find.text('2026-12-01'), findsOneWidget);
      await tap(tester, find.text(l.servingTrend));
      for (final entry in {
        'headcount': l.servingCount,
        'wages': l.servingExpense,
        'outstanding': l.servingOutstanding,
        'rate': l.servingRate,
      }.entries) {
        await tap(tester, find.byType(DropdownButtonFormField<String>));
        await tap(tester, find.text(entry.value).last);
        expect(api.requests.last.path, '/serving/report');
        expect(api.requests.last.queryParameters, {
          'period': 'custom',
          'from': '2026-12-01',
          'to': '2026-12-31',
          'page': 1,
          'sort': entry.key,
        });
        expect(find.text(l.workRank(1, 'Test wedding')), findsOneWidget);
      }
      await tap(tester, find.text(l.workRank(1, 'Test wedding')));
      expect(opened, [12]);
      await tap(tester, find.text(l.workPaymentHistory));
      expect(api.requests.last.path, '/serving/payments');
      expect(api.requests.last.queryParameters, {
        'period': 'custom',
        'from': '2026-12-01',
        'to': '2026-12-31',
        'page': 1,
      });
      expect(find.text('₹3,200.00'), findsOneWidget);
      expect(find.text('Receipt 101'), findsOneWidget);
      expect(find.text(l.paymentPayer), findsNothing);
      await tap(tester, find.text('Test wedding'));
      expect(opened, [12, 12]);
      expect(tester.takeException(), isNull);
    },
  );
}
