import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sadguru_catering/features/finance/owners/ledger.dart';
import 'package:sadguru_catering/core/network/api_exception.dart';
import 'package:sadguru_catering/features/expenses/controllers/expense_controller.dart';
import 'package:sadguru_catering/features/expenses/models/expense.dart';
import 'package:sadguru_catering/features/expenses/services/expense_service_contract.dart';

class _FakeExpenseService implements ExpenseServiceContract {
  _FakeExpenseService(this.financials);

  ExpenseFinancials financials;
  bool shouldFail = false;
  int loadCount = 0;
  int createCount = 0;
  int deleteCount = 0;

  @override
  Future<ExpenseFinancials> getExpenses(int eventId) async {
    loadCount++;
    if (shouldFail) {
      throw const ApiException(message: 'Unable to connect to the server');
    }
    return financials;
  }

  @override
  Future<Expense> createExpense({
    required int eventId,
    required String description,
    required String amount,
    required ExpensePayment payment,
  }) async {
    createCount++;
    return _expense(2, description, amount);
  }

  @override
  Future<void> deleteExpense({
    required int eventId,
    required int expenseId,
  }) async {
    deleteCount++;
  }
}

class _OwnerExpenseService extends _FakeExpenseService
    implements ExpenseOwnerStatements {
  _OwnerExpenseService(super.financials);

  @override
  bool get owner => true;
  int statementReads = 0;
  Future<OwnerStatement> Function() readStatement = () async =>
      const OwnerStatement({}, [], 0);

  @override
  Future<OwnerStatement> getOwnerStatement(int eventId) {
    statementReads++;
    return readStatement();
  }
}

Expense _expense(int id, String description, String amount) => Expense(
  id: id,
  eventId: 1,
  description: description,
  amount: amount,
  createdAt: DateTime.utc(2026, 9, 3, 10),
);

void main() {
  test(
    'ordinary expenses appear while the owner statement is pending',
    () async {
      final pending = Completer<OwnerStatement>();
      final service = _OwnerExpenseService(
        ExpenseFinancials(
          eventId: 1,
          totalExpenses: '100.00',
          expenses: [_expense(1, 'Supplies', '100.00')],
        ),
      )..readStatement = () => pending.future;
      final controller = ExpenseController(eventId: 1, service: service);
      final load = controller.load();
      await Future<void>.delayed(Duration.zero);
      expect(controller.hasFinancials, isTrue);
      expect(controller.isLoading, isFalse);
      expect(controller.isStatementLoading, isTrue);
      expect(controller.totalExpenses, '100.00');
      pending.completeError(
        const ApiException(message: 'Unable to connect to the server'),
      );
      await load;
      expect(controller.error, isNull);
      expect(controller.statement, isNull);
      expect(controller.statementError, isNotNull);
      expect(controller.expenses.single.description, 'Supplies');
      service.readStatement = () async => const OwnerStatement({}, [], 0);
      await controller.retryOwnerStatement();
      expect(controller.statement, isNotNull);
      expect(controller.statementError, isNull);
      expect(service.loadCount, 1);
      expect(service.statementReads, 2);
      controller.dispose();
    },
  );

  test('late owner statement cannot replace a newer refresh', () async {
    final pending = Completer<OwnerStatement>();
    final service = _OwnerExpenseService(
      const ExpenseFinancials(eventId: 1, totalExpenses: '0.00', expenses: []),
    )..readStatement = () => pending.future;
    final controller = ExpenseController(eventId: 1, service: service);
    final first = controller.load();
    const newer = OwnerStatement({'revision': 'new'}, [], 0);
    service.readStatement = () async => newer;
    await controller.refresh();
    pending.complete(const OwnerStatement({'revision': 'old'}, [], 0));
    await first;
    expect(controller.statement, same(newer));
    expect(controller.isStatementLoading, isFalse);
    controller.dispose();
  });

  test(
    'owner statement failure does not fail an already saved expense',
    () async {
      final service =
          _OwnerExpenseService(
              const ExpenseFinancials(
                eventId: 1,
                totalExpenses: '10.00',
                expenses: [],
              ),
            )
            ..readStatement = () async =>
                throw const ApiException(message: 'Unavailable');
      final controller = ExpenseController(eventId: 1, service: service);
      expect(
        await controller.createExpense(
          description: 'Food',
          amount: '10.00',
          payment: const ExpensePayment(
            payer: 'me',
            date: '2025-01-01',
            method: 'cash',
            reference: '',
            requestId: '00000000-0000-4000-8000-000000000001',
          ),
        ),
        isTrue,
      );
      expect(service.createCount, 1);
      expect(controller.error, isNull);
      expect(controller.statementError, isNotNull);
      controller.dispose();
    },
  );

  test('disposal ignores late statement completion', () async {
    final pending = Completer<OwnerStatement>();
    final service = _OwnerExpenseService(
      const ExpenseFinancials(eventId: 1, totalExpenses: '0.00', expenses: []),
    )..readStatement = () => pending.future;
    final controller = ExpenseController(eventId: 1, service: service);
    final load = controller.load();
    controller.dispose();
    pending.complete(const OwnerStatement({}, [], 0));
    await load;
    expect(controller.statement, isNull);
  });

  test('loads canonical expenses and total', () async {
    final service = _FakeExpenseService(
      ExpenseFinancials(
        eventId: 1,
        totalExpenses: '20000.00',
        expenses: [_expense(1, 'Food supplies', '20000.00')],
      ),
    );
    final controller = ExpenseController(eventId: 1, service: service);

    await controller.load();

    expect(controller.expenses.single.description, 'Food supplies');
    expect(controller.totalExpenses, '20000.00');
    expect(controller.error, isNull);
  });

  test('maps load error and retry recovers', () async {
    final service = _FakeExpenseService(
      const ExpenseFinancials(eventId: 1, totalExpenses: '0.00', expenses: []),
    )..shouldFail = true;
    final controller = ExpenseController(eventId: 1, service: service);

    await controller.load();
    expect(controller.error, isNotNull);

    service.shouldFail = false;
    await controller.retry();
    expect(controller.error, isNull);
    expect(service.loadCount, 2);
  });

  test('create and delete refresh canonical state', () async {
    final service = _FakeExpenseService(
      const ExpenseFinancials(eventId: 1, totalExpenses: '0.00', expenses: []),
    );
    final controller = ExpenseController(eventId: 1, service: service);

    expect(
      await controller.createExpense(
        description: 'Food',
        amount: '10.00',
        payment: const ExpensePayment(
          payer: 'me',
          date: '2025-01-01',
          method: 'cash',
          reference: '',
          requestId: '00000000-0000-4000-8000-000000000001',
        ),
      ),
      isTrue,
    );
    expect(await controller.deleteExpense(2), isTrue);
    expect(service.createCount, 1);
    expect(service.deleteCount, 1);
    expect(service.loadCount, 2);
  });
}
