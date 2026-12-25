import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/core/network/api_client.dart';
import 'package:sadguru_catering/features/expenses/controllers/expense_controller.dart';
import 'package:sadguru_catering/features/expenses/screens/expense_list_screen.dart';
import 'package:sadguru_catering/features/expenses/services/expense_service.dart';
import 'package:sadguru_catering/features/finance/owners/ledger.dart';
import 'package:sadguru_catering/features/finance/owners/owner_screen.dart';
import 'package:sadguru_catering/features/finance/owners/settlement_screen.dart';
import 'package:sadguru_catering/features/finance/owners/statement_export.dart';
import 'package:sadguru_catering/localization/app_localizations.dart';

Json claim(int id, String amount) => {
  'claim_id': id,
  'expense_id': id,
  'kind': 'claim',
  'event_id': 1,
  'title': 'Wedding',
  'spent': amount,
  'received': '0.00',
  'remaining': amount,
  'description': 'Supplies $id',
  'payer': 'me',
  'payment_method': 'upi',
  'payment_reference': '=formula()',
  'activity_date': '2025-11-${id + 10}',
  'recorded_by': 42,
};

Json statement() => {
  'summary': {
    'opening': '10000.00',
    'current': '13200.00',
    'closing': '13200.00',
    'spent': '3200.00',
    'received': '0.00',
    'unclassified': '0.00',
    'total_manual': '13200.00',
    'revision': 1,
    'people': [
      {
        'payer': 'me',
        'current': '13200.00',
        'received': '0.00',
        'manual': '13200.00',
        'workforce': '0.00',
      },
    ],
  },
  'page': {
    'total': 2,
    'rows': [claim(2, '3200.00'), claim(1, '10000.00')],
  },
};

ApiClient fake(List<RequestOptions> calls) {
  final dio = Dio(BaseOptions(baseUrl: 'http://fixture.invalid'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (o, h) {
        calls.add(o);
        final data = switch (o.path) {
          '/owners/statement' => statement(),
          '/events/1/financials' => {
            'event_id': 1,
            'total_expenses': '13200.00',
            'expenses': [
              for (final id in [1, 2])
                {
                  'event_id': 1,
                  'id': id,
                  'description': 'Supplies $id',
                  'amount': id == 1 ? '10000.00' : '3200.00',
                  'created_at': '2025-11-11 10:00:00+00',
                },
            ],
          },
          '/owners/settlements' || '/owners/reversals' => {'settlement_id': 1},
          _ => throw StateError(o.path),
        };
        h.resolve(
          Response(
            requestOptions: o,
            data: {'data': data},
            statusCode: o.method == 'GET' ? 200 : 201,
          ),
        );
      },
    ),
  );
  return ApiClient(baseUrl: 'http://fixture.invalid', dio: dio);
}

Widget app(Widget child, {String locale = 'en'}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: Locale(locale),
  home: Scaffold(body: child),
);

void main() {
  test('allocations are oldest first, exact to paise, and bounded', () {
    final rows = OwnerStatement.parse(statement()).rows;
    expect(allocate(rows, paise('10000.01')!), [
      {'claim_id': 1, 'amount': '10000.00'},
      {'claim_id': 2, 'amount': '0.01'},
    ]);
    expect(allocate(rows, paise('13200')!).last['amount'], '3200.00');
    expect(() => allocate(rows, paise('13200.01')!), throwsArgumentError);
    expect(paise('12.333'), isNull);
    expect(decimal(paise('9999999999.99')!), '9999999999.99');
  });
  test('statement export uses filters and all totals, escapes formulas and rejects missing pages', () async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    final data = OwnerStatement.parse(statement());
    final table = statementTable(l, data, 'Me', '2025-11-01 – 2025-11-30');
    final csv = statementCsv(table);
    expect(csv, contains('"Me","2025-11-01 – 2025-11-30","INR"'));
    expect(csv, contains('"Opening outstanding","10000.00"'));
    expect(csv, contains('"Closing outstanding","13200.00"'));
    expect(csv, contains("'=formula()"));
    expect(
      statementCsv([
        ['"Quoted"', '-100.01'],
      ]),
      contains('"""Quoted""","-100.01"'),
    );
    expect(
      () => statementTable(
        l,
        OwnerStatement(data.summary, data.rows, 3),
        'Me',
        '',
      ),
      throwsStateError,
    );
  });

  test(
    'export preserves pending, history and event breakdown filters',
    () async {
      final l = await AppLocalizations.delegate.load(const Locale('en'));
      final source = OwnerStatement.parse(statement());
      final pending = OwnerStatement(source.summary, [
        OwnerEntry({...claim(1, '10000.00'), 'remaining': '5000.00'}),
      ], 1);
      final pendingTable = statementTable(
        l,
        pending,
        'Me',
        'Last month',
        mode: 'pending',
      );
      expect(pendingTable.first, contains(l.ownerPending));
      expect(pendingTable.first, contains(l.ownerCarry));
      expect(
        pendingTable.last[pendingTable[6].indexOf(l.ownerBalance)],
        '5000.00',
      );
      final history = OwnerStatement(source.summary, [
        OwnerEntry({
          ...claim(1, '0.00'),
          'kind': 'payment',
          'settlement_id': 7,
          'received': '5000.00',
        }),
      ], 1);
      final historyTable = statementTable(
        l,
        history,
        'Me',
        'Last month',
        mode: 'history',
      );
      expect(historyTable.first, contains(l.ownerHistory));
      expect(
        historyTable.last[historyTable[6].indexOf(l.ownerReceived)],
        '5000.00',
      );
      final events = OwnerStatement(source.summary, [
        OwnerEntry({
          'event_id': 1,
          'title': 'Wedding',
          'event_date': '2025-11-11',
          'spent': '10000.00',
          'received': '5000.00',
          'net': '5000.00',
        }),
      ], 1);
      final eventsTable = statementTable(
        l,
        events,
        'Me',
        'Last month',
        mode: 'events',
      );
      expect(eventsTable.first, contains(l.eventFinancialBreakdown));
      expect(eventsTable.last, [
        '#1 Wedding',
        '2025-11-11',
        '10000.00',
        '5000.00',
        '5000.00',
      ]);
    },
  );
  testWidgets(
    'Me opens bulk reimbursement, verifies a partial allocation then refreshes',
    (tester) async {
      final calls = <RequestOptions>[];
      await tester.pumpWidget(app(OwnerScreen(api: fake(calls))));
      await tester.pumpAndSettle();
      expect(calls.single.queryParameters, contains('from'));
      expect(calls.single.queryParameters, isNot(contains('payer')));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Me'));
      await tester.pumpAndSettle();
      expect(calls.last.queryParameters['payer'], 'me');
      await tester.ensureVisible(find.text('Record reimbursement'));
      await tester.tap(find.text('Record reimbursement'));
      await tester.pumpAndSettle();
      expect(calls.last.queryParameters['mode'], 'pending');
      expect(find.text('13200.00'), findsOneWidget);
      final field = find.widgetWithText(TextFormField, 'Payment amount');
      await tester.enterText(field, '10000.01');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Record reimbursement'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final save = calls.singleWhere((r) => r.method == 'POST');
      expect(save.path, '/owners/settlements');
      expect(save.data['payer'], 'me');
      expect(save.data['request_id'], hasLength(36));
      expect(save.data['allocations'], [
        {'claim_id': 1, 'amount': '10000.00'},
        {'claim_id': 2, 'amount': '0.01'},
      ]);
      expect(calls.last.path, '/owners/statement');
    },
  );

  testWidgets(
    'reversal confirms whole settlement and requires correction reason',
    (tester) async {
      final calls = <RequestOptions>[];
      final reverse = OwnerEntry({
        ...claim(1, '520.00'),
        'kind': 'payment',
        'settlement_id': 55,
        'settlement_total': '720.00',
      });
      await tester.pumpWidget(
        app(
          SettlementScreen(
            api: fake(calls),
            payer: 'me',
            query: {},
            reverse: reverse,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('720.00'), findsOneWidget);
      final button = find.widgetWithText(
        FilledButton,
        'Reverse full settlement',
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.enterText(find.byType(TextFormField), 'Wrong receipt');
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls.single.path, '/owners/reversals');
      expect(calls.single.data['reason'], 'Wrong receipt');
      expect(calls.single.data['settlement_id'], 55);
    },
  );

  for (final owner in [true, false]) {
    testWidgets(
      'event expense payer privacy and deletion protection for owner=$owner',
      (tester) async {
        final calls = <RequestOptions>[];
        final controller = ExpenseController(
          eventId: 1,
          service: ExpenseService(fake(calls), owner: owner),
        );
        await tester.pumpWidget(
          app(ExpenseListScreen(controller: controller, canEdit: owner)),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Personal contributions'),
          owner ? findsOneWidget : findsNothing,
        );
        expect(calls.any((o) => o.path.startsWith('/owners/')), owner);
        if (owner) {
          await tester.scrollUntilVisible(
            find.textContaining('Paid by · Me · 2025-11-11'),
            200,
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('Paid by · Me'), findsWidgets);
          await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Dad'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(ChoiceChip, 'Dad'));
          await tester.pumpAndSettle();
          expect(find.text('No expense records'), findsOneWidget);
        } else {
          expect(find.textContaining('Paid by'), findsNothing);
        }
        expect(find.byIcon(Icons.delete_outline), findsNothing);
      },
    );
  }

  testWidgets('Telugu owner statement on a compact phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(OwnerScreen(api: fake([])), locale: 'te'));
    await tester.pumpAndSettle();
    final l = await AppLocalizations.delegate.load(const Locale('te'));
    expect(find.text(l.ownerSettlements), findsOneWidget);
    expect(find.text(l.ownerCurrent), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
