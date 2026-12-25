import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/expense.dart';
import '../../finance/owners/ledger.dart';
import 'expense_service_contract.dart';

abstract interface class ExpenseClassification {
  Future<void> classify(int eventId, int expenseId, String payer);
}

class ExpenseService implements ExpenseClassification, ExpenseOwnerStatements {
  const ExpenseService(this._apiClient, {this.owner = false});
  @override
  final bool owner;

  @override
  Future<void> classify(int eventId, int expenseId, String payer) async {
    await _apiClient.post<Json>(
      '/owners/classify',
      data: {'event_id': eventId, 'expense_id': expenseId, 'payer': payer},
    );
  }

  final ApiClient _apiClient;

  @override
  Future<ExpenseFinancials> getExpenses(int eventId) async {
    final response = await _apiClient.get<ExpenseFinancials>(
      '/events/$eventId/financials',
      parser: (data) =>
          ExpenseFinancials.fromJson(Map<String, dynamic>.from(data as Map)),
    );

    return response.data;
  }

  @override
  Future<OwnerStatement> getOwnerStatement(int eventId) async {
    if (!owner) {
      throw const ApiException(
        message: 'Owner permission required',
        statusCode: 403,
      );
    }
    return OwnerStatement.fetch(_apiClient, {
      'event_id': eventId,
      'mode': 'claims',
    }, complete: true);
  }

  @override
  Future<Expense> createExpense({
    required int eventId,
    required String description,
    required String amount,
    required ExpensePayment payment,
  }) async {
    final response = await _apiClient.post<Expense>(
      '/owners/expenses',
      data: {
        'event_id': eventId,
        'description': description,
        'amount': amount,
        ...payment.toJson(),
      },
      parser: (data) =>
          Expense.fromJson(Map<String, dynamic>.from(data as Map)),
    );

    return response.data;
  }

  @override
  Future<void> deleteExpense({required int eventId, required int expenseId}) {
    return _apiClient.delete('/events/$eventId/expenses/$expenseId');
  }
}
