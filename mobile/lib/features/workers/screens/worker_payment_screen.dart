import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/event_worker_controller.dart';
import '../models/worker.dart';
import '../models/serving.dart';
import '../widgets/workforce_display.dart';

class WorkerPaymentScreen extends StatefulWidget {
  const WorkerPaymentScreen({
    required this.controller,
    this.assignment,
    this.group,
    required this.canEdit,
    super.key,
  }) : assert((assignment == null) != (group == null));

  final EventWorkerController controller;
  final EventWorker? assignment;
  final ServingGroup? group;
  final bool canEdit;

  @override
  State<WorkerPaymentScreen> createState() => _WorkerPaymentScreenState();
}

class _WorkerPaymentScreenState extends State<WorkerPaymentScreen> {
  final _formKey = GlobalKey<FormState>();

  final _amountController = TextEditingController();
  final _referenceController = TextEditingController();

  late DateTime _paymentDate;

  WorkerPaymentMethod _paymentMethod = WorkerPaymentMethod.cash;

  bool _saving = false;
  String? _errorMessage;

  EventWorkerController get controller => widget.controller;

  EventWorker? get assignment => widget.assignment == null
      ? null
      : controller.findAssignment(widget.assignment!.id);
  ServingGroup? get group => widget.group == null ? null : controller.group;
  int get target => widget.group?.id ?? widget.assignment!.id;
  String? payer;

  String get _pendingAmount =>
      group?.pending ?? assignment?.pendingAmount ?? '0.00';

  bool get _canSubmit =>
      widget.canEdit &&
      !_saving &&
      !controller.isBusy &&
      !controller.isStale &&
      !controller.paymentBlocked &&
      !controller.hasPendingPayment &&
      controller.hasLoaded &&
      (widget.group != null
          ? (group?.id == target && group!.payable && !controller.servingFailed)
          : assignment?.canRecordPayment == true);

  @override
  void initState() {
    super.initState();

    _paymentDate = _todayInIndia();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();

    super.dispose();
  }

  /// Current business date in Indian Standard Time.
  DateTime _todayInIndia() {
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );

    return DateTime(now.year, now.month, now.day);
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  /// Convert money to integer paise without floating point.
  int? _toPaise(String value) {
    final text = value.trim();

    if (!RegExp(r'^[0-9]{1,10}(\.[0-9]{1,2})?$').hasMatch(text)) {
      return null;
    }

    final parts = text.split('.');

    final rupees = int.parse(parts[0]);

    final paise = parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0;

    return rupees * 100 + paise;
  }

  String? _validateAmount(String? value) {
    final amount = _toPaise(value ?? '');

    if (amount == null || amount <= 0) {
      return AppLocalizations.of(context)!.invalidAmount;
    }

    final pending = _toPaise(_pendingAmount);

    if (pending == null || amount > pending) {
      return AppLocalizations.of(context)!.workLimitAmount('₹$_pendingAmount');
    }

    return null;
  }

  String? _validateReference(String? value) {
    if ((value?.trim() ?? '').runes.length > 150) {
      return AppLocalizations.of(context)!.maxCharacters(150);
    }

    return null;
  }

  Future<void> _selectDate() async {
    if (!_canSubmit) {
      return;
    }

    final today = _todayInIndia();

    final selected = await showDatePicker(
      context: context,
      initialDate: _paymentDate.isAfter(today) ? today : _paymentDate,
      firstDate: DateTime(1900),
      lastDate: today,
      currentDate: today,
    );

    if (!mounted || selected == null) {
      return;
    }

    setState(() {
      _paymentDate = selected;
    });
  }

  Future<void> _confirmPayment() async {
    if (!_canSubmit || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    FocusScope.of(context).unfocus();

    final l10n = AppLocalizations.of(context)!;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(AppLocalizations.of(context)!.workConfirmPayment),
        content: Text(
          l10n.workConfirmDetails(
            assignment?.workerName ?? l10n.servingStaff,
            '₹${_amountController.text.trim()}',
            '${methodName(l10n, _paymentMethod)} · ${fundingLabel(l10n, payer!)}',
            _formatDate(_paymentDate),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(AppLocalizations.of(context)!.workRecord),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true || !_canSubmit) {
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final reference = _referenceController.text.trim();

    await _executePayment(
      () => controller.recordPayment(
        assignmentId: target,
        serving: widget.group != null,
        payer: payer == "business" ? null : payer,
        amount: _amountController.text.trim(),
        paymentDate: _formatDate(_paymentDate),
        paymentMethod: _paymentMethod,
        paymentReference: reference.isEmpty ? null : reference,
      ),
    );
  }

  Future<void> _retryPayment() async {
    final pending = controller.pendingPayment;

    if (!widget.canEdit ||
        _saving ||
        controller.isBusy ||
        pending == null ||
        pending.serving != (widget.group != null) ||
        pending.assignmentId != target) {
      return;
    }

    await _executePayment(controller.retryPendingPayment);
  }

  Future<void> _executePayment(
    Future<WorkerPayment?> Function() operation,
  ) async {
    final l10n = AppLocalizations.of(context)!;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    final payment = await operation();

    if (!mounted) {
      return;
    }

    if (payment != null) {
      Navigator.of(context).pop(payment);
      return;
    }

    final error = controller.error;

    setState(() {
      _saving = false;

      _errorMessage = error == null
          ? AppLocalizations.of(context)!.unknownError
          : localizedAppErrorMessage(l10n, error);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final enabled = _canSubmit;
        final pending = controller.pendingPayment;

        return PopScope(
          canPop: !_saving,
          child: Scaffold(
            appBar: AppBar(title: Text(AppLocalizations.of(context)!.workPay)),
            body: SafeArea(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.medium),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.medium),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              assignment?.workerName ?? l10n.servingStaff,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              assignment?.workRole ??
                                  '${group?.headcount} × ${inr(group?.rate ?? widget.group!.rate)}',
                            ),

                            const Divider(),

                            _amountRow(
                              AppLocalizations.of(context)!.workEarned,
                              group?.cost ?? assignment?.earnedWage,
                            ),

                            _amountRow(
                              AppLocalizations.of(context)!.workPaidAlready,
                              group?.paid ?? assignment?.paidAmount,
                            ),

                            _amountRow(
                              AppLocalizations.of(context)!.workBalance,
                              _pendingAmount,
                              emphasized: true,
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: AppSpacing.large),

                    Text(AppLocalizations.of(context)!.workSign),

                    const SizedBox(height: AppSpacing.medium),

                    TextFormField(
                      controller: _amountController,
                      enabled: enabled,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context)!
                            .workPaymentAmount,
                        prefixText: '₹ ',
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateAmount,
                    ),

                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: enabled
                            ? () {
                                _amountController.text = _pendingAmount;
                              }
                            : null,
                        child: Text(AppLocalizations.of(context)!.workFull),
                      ),
                    ),

                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      itemHeight: null,
                      decoration: InputDecoration(
                        labelText: l10n.paymentPayer,
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        for (final id in ['me', 'dad', 'business'])
                          DropdownMenuItem(
                            value: id,
                            child: Text(fundingLabel(l10n, id)),
                          ),
                      ],
                      validator: (value) =>
                          value == null ? l10n.servingSelect : null,
                      onChanged: enabled
                          ? (value) => setState(() => payer = value)
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    DropdownButtonFormField<WorkerPaymentMethod>(
                      isExpanded: true,
                      itemHeight: null,
                      initialValue: _paymentMethod,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context)!.workMethod,
                        border: OutlineInputBorder(),
                      ),
                      items: WorkerPaymentMethod.values
                          .map(
                            (method) => DropdownMenuItem(
                              value: method,
                              child: Text(methodName(l10n, method)),
                            ),
                          )
                          .toList(),
                      onChanged: enabled
                          ? (value) {
                              if (value != null) {
                                setState(() {
                                  _paymentMethod = value;
                                });
                              }
                            }
                          : null,
                    ),

                    const SizedBox(height: AppSpacing.medium),

                    OutlinedButton.icon(
                      onPressed: enabled ? _selectDate : null,
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(
                        l10n.workDateValue(_formatDate(_paymentDate)),
                      ),
                    ),

                    const SizedBox(height: AppSpacing.medium),

                    TextFormField(
                      controller: _referenceController,
                      enabled: enabled,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context)!
                            .workOptionalRef,
                        hintText: AppLocalizations.of(context)!.workRefHint,
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateReference,
                    ),

                    if (_errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.medium),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],

                    if (pending != null) ...[
                      const SizedBox(height: AppSpacing.medium),

                      Card(
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.medium),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLocalizations.of(context)!.workRecovery,
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),

                              const SizedBox(height: 8),

                              Text(
                                l10n.workIntent(
                                  pending.assignmentId,
                                  '₹${pending.amount}',
                                  pending.paymentDate,
                                ),
                              ),

                              Text(
                                AppLocalizations.of(context)!.workRecoveryHint,
                              ),

                              if (pending.serving == (widget.group != null) &&
                                  pending.assignmentId == target)
                                TextButton.icon(
                                  onPressed:
                                      widget.canEdit &&
                                          !_saving &&
                                          !controller.isBusy
                                      ? _retryPayment
                                      : null,
                                  icon: const Icon(Icons.refresh),
                                  label: Text(
                                    AppLocalizations.of(context)!.workRetry,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    if (controller.paymentBlocked &&
                        pending == null &&
                        !_saving)
                      Text(l10n.workRecoveryHint),
                    if (controller.isStale && pending == null)
                      TextButton.icon(
                        onPressed: controller.isBusy || _saving
                            ? null
                            : controller.refresh,
                        icon: const Icon(Icons.refresh),
                        label: Text(AppLocalizations.of(context)!.refresh),
                      ),

                    if (_saving) ...[
                      const SizedBox(height: AppSpacing.medium),
                      const LinearProgressIndicator(),
                    ],

                    const SizedBox(height: AppSpacing.large),

                    FilledButton.icon(
                      onPressed: enabled ? _confirmPayment : null,
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(AppLocalizations.of(context)!.workRecord),
                    ),

                    const SizedBox(height: AppSpacing.small),

                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _amountRow(String label, String? amount, {bool emphasized = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Flexible(
            child: Text(
              amount == null ? '—' : inr(amount),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: emphasized ? Theme.of(context).colorScheme.error : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
