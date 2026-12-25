import 'package:flutter/foundation.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/errors/error_handler.dart';
import '../../../core/network/api_exception.dart';
import '../models/income.dart';
import '../services/income_service_contract.dart';

class IncomeController extends ChangeNotifier {
  IncomeController({required this.eventId, required this.service});

  final int eventId;
  final IncomeServiceContract service;

  List<Income> _incomes = const [];
  String _totalIncome = '0.00';
  AppError? _error;
  bool _isLoading = false;
  int _request = 0;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _request++;
    super.dispose();
  }

  bool _isMutating = false;

  List<Income> get incomes => List.unmodifiable(_incomes);
  String get totalIncome => _totalIncome;
  AppError? get error => _error;
  bool get isLoading => _isLoading;
  bool get isMutating => _isMutating;

  Future<void> load() async {
    if (_disposed) return;
    final request = ++_request;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final financials = await service.getIncome(eventId);
      if (request == _request) _applyFinancials(financials);
    } on ApiException catch (exception) {
      if (request == _request) {
        _error = ErrorHandler.fromApiException(exception);
      }
    } finally {
      if (request == _request) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> refresh() => load();

  Future<bool> createIncome({
    required String description,
    required String amount,
    String? requestId,
  }) {
    return _runMutation(() async {
      await service.createIncome(
        eventId: eventId,
        description: description,
        amount: amount,
        requestId: requestId,
      );
      await load();
    });
  }

  Future<bool> deleteIncome(int incomeId) {
    return _runMutation(() async {
      await service.deleteIncome(eventId: eventId, incomeId: incomeId);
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

  void _applyFinancials(IncomeFinancials financials) {
    _incomes = List.unmodifiable(financials.income);
    _totalIncome = financials.totalIncome;
  }

  // The POST has already succeeded if only the subsequent read fails.
  // Keep that error on the list instead of inviting a duplicate submission.
  Future<bool> _runMutation(Future<void> Function() mutation) async {
    if (_disposed || _isMutating) return false;
    _request++;
    _isLoading = false;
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
