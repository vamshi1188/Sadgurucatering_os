import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../dashboard/services/dashboard_date_range_service.dart';
import '../../finance/owners/ledger.dart';
import '../../finance/owners/payment_fields.dart';
import '../models/expense.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/expense_controller.dart';

class CreateExpenseScreen extends StatefulWidget {
  const CreateExpenseScreen({
    required this.controller,
    this.onCreated,
    super.key,
  });

  final ExpenseController controller;
  final VoidCallback? onCreated;

  @override
  State<CreateExpenseScreen> createState() => _CreateExpenseScreenState();
}

class _CreateExpenseScreenState extends State<CreateExpenseScreen> {
  String? _payer;
  String _method = 'cash';
  DateTime _date = indiaToday();
  final _reference = TextEditingController();
  final _requestId = const Uuid().v4();
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();

  @override
  void dispose() {
    _reference.dispose();
    _descriptionController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final success = await widget.controller.createExpense(
      payment: ExpensePayment(
        payer: _payer!,
        date: dayKey(_date),
        method: _method,
        reference: _reference.text.trim(),
        requestId: _requestId,
      ),
      description: _descriptionController.text.trim(),
      amount: _amountController.text.trim(),
    );

    if (!mounted) {
      return;
    }

    if (success) {
      widget.onCreated?.call();
      if (widget.onCreated == null) {
        Navigator.of(context).pop();
      }
      return;
    }

    final error = widget.controller.error;
    if (error != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(localizedAppErrorMessage(l10n, error))),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(l10n.addExpense)),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.medium),
            children: [
              AppTextField(
                controller: _descriptionController,
                label: l10n.description,
                enabled: !widget.controller.isMutating,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.requiredDescription;
                  }
                  if (value.trim().length > 255) {
                    return l10n.invalidDescription;
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.medium),
              AppTextField(
                controller: _amountController,
                label: l10n.amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                enabled: !widget.controller.isMutating,
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.split('.').first.length > 10 ||
                      (paise(text) ?? BigInt.zero) <= BigInt.zero) {
                    return l10n.invalidAmount;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              PayerPicker(
                value: _payer,
                onChanged: widget.controller.isMutating
                    ? null
                    : (v) => setState(() => _payer = v),
              ),
              PaymentFields(
                date: _date,
                onDate: (v) => setState(() => _date = v),
                method: _method,
                onMethod: (v) => setState(() => _method = v),
                reference: _reference,
                enabled: !widget.controller.isMutating,
                expense: true,
              ),
              const SizedBox(height: AppSpacing.medium),
              PrimaryButton(
                label: l10n.save,
                icon: Icons.save_outlined,
                isLoading: widget.controller.isMutating,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
