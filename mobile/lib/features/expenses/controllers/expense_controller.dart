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
  int _statementVersion = 0;
  bool _disposed = false;
  bool _hasFinancials = false;
  bool _isStatementLoading = false;
  AppError? _statementError;
  OwnerStatement? _statement;

  OwnerStatement? get statement => _statement;
  bool get hasFinancials => _hasFinancials;
  bool get hasOwnerStatement => _ownerService != null;
  bool get isStatementLoading => _isStatementLoading;
  AppError? get statementError => _statementError;

  ExpenseOwnerStatements? get _ownerService {
    final current = service;
    if (current is ExpenseOwnerStatements && current.owner) return current;
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _version++;
    _statementVersion++;
    _statement = null;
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
    final owner = _ownerService;
    // Never combine a fresh expense list with an old payer classification.
    if (owner != null) {
      _statement = null;
      _statementError = null;
    }
    notifyListeners();
    await Future.wait<void>([
      _loadFinancials(version),
      if (owner != null) _loadStatement(owner),
    ]);
  }

  AppError _readError(Object failure) => failure is ApiException
      ? ErrorHandler.fromApiException(failure)
      : const AppError(
          type: AppErrorType.unknown,
          message: 'Invalid server response',
        );

  Future<void> _loadFinancials(int version) async {
    try {
      final data = await service.getExpenses(eventId);
      if (version == _version) _applyFinancials(data);
    } catch (failure) {
      if (version == _version) _error = _readError(failure);
    } finally {
      if (version == _version) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadStatement(ExpenseOwnerStatements owner) async {
    final version = ++_statementVersion;
    _statement = null;
    _statementError = null;
    _isStatementLoading = true;
    notifyListeners();
    try {
      final data = await owner.getOwnerStatement(eventId);
      if (version == _statementVersion) _statement = data;
    } catch (failure) {
      if (version == _statementVersion) _statementError = _readError(failure);
    } finally {
      if (version == _statementVersion) {
        _isStatementLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> retryOwnerStatement() async {
    if (_disposed || _isMutating || _isLoading) return;
    final owner = _ownerService;
    if (owner != null) await _loadStatement(owner);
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
    // Keep supporting the existing service contract and embedded test fixtures.
    if (_ownerService == null) _statement = financials.statement;
    _totalExpenses = financials.totalExpenses;
    _hasFinancials = true;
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
    // A response from a pre-mutation read must not restore stale money data.
    _version++;
    _statementVersion++;
    _isLoading = false;
    _isStatementLoading = false;
    if (_ownerService != null) {
      _statement = null;
      _statementError = null;
    }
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
