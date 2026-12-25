import '../../finance/owners/ledger.dart';
import '../models/expense.dart';

abstract interface class ExpenseServiceContract {
  Future<ExpenseFinancials> getExpenses(int eventId);

  Future<Expense> createExpense({
    required int eventId,
    required String description,
    required String amount,
    required ExpensePayment payment,
  });

  Future<void> deleteExpense({required int eventId, required int expenseId});
}

/// Optional capability: ordinary financial reads never depend on this ledger.
abstract interface class ExpenseOwnerStatements
    implements ExpenseServiceContract {
  bool get owner;
  Future<OwnerStatement> getOwnerStatement(int eventId);
}
