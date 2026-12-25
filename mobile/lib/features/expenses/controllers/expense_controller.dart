import 'package:flutter/foundation.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_exception.dart';
import '../models/expense.dart';
import '../services/expense_service.dart';
import '../../finance/owners/ledger.dart';
import '../services/expense_service_contract.dart';

class ExpenseController extends ChangeNotifier {
  ExpenseController({required this.eventId, required this.service});

  final int eventId;
  final ExpenseServiceContract service;

  int _version = 0;
  bool _disposed = false;
  OwnerStatement? _statement;
  OwnerStatement? get statement => _statement;
  @override
  void dispose() {
    _disposed = true;
    _version++;
    super.dispose();
  }

  List<Expense> _expenses = const [];
  String _totalExpenses = '0.00';
  AppError? _error;
  bool _isLoading = false;
  bool _isMutating = false;

  List<Expense> get expenses => List.unmodifiable(_expenses);
  String get totalExpenses => _totalExpenses;
  AppError? get error => _error;
  bool get isLoading => _isLoading;
  bool get isMutating => _isMutating;

  Future<void> load() async {
    if (_disposed) return;
    final version = ++_version;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final data = await service.getExpenses(eventId);
      if (version == _version) _applyFinancials(data);
    } on ApiException catch (exception) {
      if (version == _version) {
        _error = ErrorHandler.fromApiException(exception);
      }
    } finally {
      if (version == _version) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> refresh() => load();

  Future<bool> createExpense({
    required String description,
    required String amount,
    required ExpensePayment payment,
  }) {
    return _runMutation(() async {
      await service.createExpense(
        eventId: eventId,
        description: description,
        amount: amount,
        payment: payment,
      );
      await load();
    });
  }

  Future<bool> deleteExpense(int expenseId) {
    return _runMutation(() async {
      await service.deleteExpense(eventId: eventId, expenseId: expenseId);
      await load();
    });
  }

  Future<void> retry() => load();

  void clearError() {
    if (_disposed || _error == null) {
      return;
    }
    _error = null;
    notifyListeners();
  }

  void _applyFinancials(ExpenseFinancials financials) {
    _expenses = List.unmodifiable(financials.expenses);
    _statement = financials.statement;
    _totalExpenses = financials.totalExpenses;
  }

  Future<bool> classify(int expenseId, String payer) => _runMutation(() async {
    await (service as ExpenseClassification).classify(
      eventId,
      expenseId,
      payer,
    );
    await load();
  });

  Future<bool> _runMutation(Future<void> Function() mutation) async {
    if (_disposed || _isMutating) return false;
    _isMutating = true;
    _error = null;
    notifyListeners();

    try {
      await mutation();
      return true;
    } on ApiException catch (exception) {
      _error = ErrorHandler.fromApiException(exception);
      return false;
    } finally {
      _isMutating = false;
      if (!_disposed) notifyListeners();
    }
  }
}
