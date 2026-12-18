
import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/event_worker_controller.dart';
import '../models/worker.dart';

class WorkerAssignmentScreen extends StatefulWidget {
  const WorkerAssignmentScreen({
    required this.controller,
    required this.canEdit,
    this.worker,
    this.assignment,
    super.key,
  }) : assert(
         (worker == null) != (assignment == null),
         'Provide either a worker or an existing assignment.',
       );

  final EventWorkerController controller;
  final bool canEdit;

  final Worker? worker;
  final EventWorker? assignment;

  @override
  State<WorkerAssignmentScreen> createState() =>
      _WorkerAssignmentScreenState();
}

class _WorkerAssignmentScreenState
    extends State<WorkerAssignmentScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _roleController;
  late final TextEditingController _agreedWageController;
  late final TextEditingController _earnedWageController;
  late final TextEditingController _notesController;

  late bool _confirmWages;

  bool _saving = false;
  String? _errorMessage;

  EventWorkerController get controller =>
      widget.controller;

  bool get _isEditing => widget.assignment != null;

  String get _workerName =>
      widget.assignment?.workerName ??
      widget.worker!.name;

  String get _paidAmount =>
      widget.assignment?.paidAmount ?? '0.00';

  bool get _hasPayments =>
      (_toPaise(_paidAmount) ?? 0) > 0;

  bool get _canSave =>
      widget.canEdit &&
      controller.hasLoaded &&
      !controller.isBusy &&
      !controller.isStale &&
      !controller.hasPendingPayment &&
      !_saving;

  @override
  void initState() {
    super.initState();

    final assignment = widget.assignment;

    _roleController = TextEditingController(
      text: assignment?.workRole ??
          widget.worker?.defaultRole ??
          '',
    );

    _agreedWageController = TextEditingController(
      text: assignment?.agreedWage ?? '',
    );

    _earnedWageController = TextEditingController(
      text: assignment?.earnedWage ?? '',
    );

    _notesController = TextEditingController(
      text: assignment?.notes ?? '',
    );

    _confirmWages =
        assignment?.isWageConfirmed ?? false;
  }

  @override
  void dispose() {
    _roleController.dispose();
    _agreedWageController.dispose();
    _earnedWageController.dispose();
    _notesController.dispose();

    super.dispose();
  }

  /// Converts a decimal amount into exact integer paise.
  /// Avoids floating-point financial calculations.
  int? _toPaise(String value) {
    final text = value.trim();

    if (!RegExp(
      r'^[0-9]{1,10}(\.[0-9]{1,2})?$',
    ).hasMatch(text)) {
      return null;
    }

    final parts = text.split('.');

    final rupees = int.parse(parts[0]);

    final paise = parts.length == 2
        ? int.parse(parts[1].padRight(2, '0'))
        : 0;

    return rupees * 100 + paise;
  }

  String? _validateRole(String? value) {
    final text = value?.trim() ?? '';

    if (text.isEmpty) {
      return 'Enter the worker role';
    }

    if (text.runes.length > 80) {
      return 'Maximum 80 characters allowed';
    }

    return null;
  }

  String? _validateWage(String? value) {
    if (_toPaise(value ?? '') == null) {
      return 'Enter a valid wage with up to two decimal places';
    }

    return null;
  }

  String? _validateEarnedWage(String? value) {
    final amount = _toPaise(value ?? '');

    if (amount == null) {
      return 'Enter valid earned wages';
    }

    final alreadyPaid = _toPaise(_paidAmount) ?? 0;

    if (amount < alreadyPaid) {
      return 'Earned wages cannot be below ₹$_paidAmount already paid';
    }

    return null;
  }

  String? _validateNotes(String? value) {
    if ((value?.trim() ?? '').runes.length > 500) {
      return 'Maximum 500 characters allowed';
    }

    return null;
  }

  void _toggleConfirmation(bool value) {
    setState(() {
      _confirmWages = value;

      if (value &&
          _earnedWageController.text.trim().isEmpty) {
        _earnedWageController.text =
            _agreedWageController.text.trim();
      }
    });
  }

  Future<void> _save() async {
    if (!_canSave ||
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;

    FocusScope.of(context).unfocus();

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    final role = _roleController.text.trim();
    final agreedWage =
        _agreedWageController.text.trim();

    final notesText = _notesController.text.trim();

    final notes =
        notesText.isEmpty ? null : notesText;

    final EventWorker? saved;

    if (_isEditing) {
      saved = await controller.updateEventWorker(
        assignmentId: widget.assignment!.id,
        workRole: role,
        agreedWage: agreedWage,
        earnedWage: _confirmWages
            ? _earnedWageController.text.trim()
            : null,
        notes: notes,
      );
    } else {
      saved = await controller.assignWorker(
        workerId: widget.worker!.id,
        workRole: role,
        agreedWage: agreedWage,
        notes: notes,
      );
    }

    if (!mounted) {
      return;
    }

    if (saved != null) {
      Navigator.of(context).pop(saved);
      return;
    }

    final error = controller.error;

    setState(() {
      _saving = false;

      _errorMessage = error == null
          ? 'Unable to save assignment'
          : localizedAppErrorMessage(l10n, error);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final enabled = _canSave;

        return PopScope(
          canPop: !_saving,
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                _isEditing
                    ? 'Edit worker assignment'
                    : 'Assign worker',
              ),
            ),
            body: SafeArea(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(
                    AppSpacing.medium,
                  ),
                  children: [
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(_workerName),
                        subtitle: Text(
                          _isEditing
                              ? 'Existing event worker'
                              : 'New event assignment',
                        ),
                      ),
                    ),

                    const SizedBox(
                      height: AppSpacing.large,
                    ),

                    TextFormField(
                      controller: _roleController,
                      enabled: enabled,
                      textCapitalization:
                          TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Work role',
                        hintText: 'Cook, helper, driver',
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateRole,
                    ),

                    const SizedBox(
                      height: AppSpacing.medium,
                    ),

                    TextFormField(
                      controller: _agreedWageController,
                      enabled: enabled,
                      keyboardType:
                          const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Agreed wage',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateWage,
                    ),

                    if (_isEditing) ...[
                      const SizedBox(
                        height: AppSpacing.medium,
                      ),

                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Confirm earned wages'),
                        subtitle: const Text(
                          'Confirm the actual amount earned '
                          'by the worker.',
                        ),
                        value: _confirmWages,
                        onChanged: enabled && !_hasPayments
                            ? _toggleConfirmation
                            : null,
                      ),

                      if (_confirmWages) ...[
                        const SizedBox(
                          height: AppSpacing.small,
                        ),

                        TextFormField(
                          controller: _earnedWageController,
                          enabled: enabled,
                          keyboardType:
                              const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Earned wages',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                          ),
                          validator: _validateEarnedWage,
                        ),

                        const SizedBox(
                          height: AppSpacing.small,
                        ),

                        Text(
                          'Already paid: ₹$_paidAmount',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium,
                        ),

                        TextButton.icon(
                          onPressed: enabled
                              ? () {
                                  _earnedWageController.text =
                                      _agreedWageController
                                          .text
                                          .trim();
                                }
                              : null,
                          icon: const Icon(Icons.copy),
                          label: const Text(
                            'Use agreed wage',
                          ),
                        ),
                      ],
                    ] else ...[
                      const SizedBox(
                        height: AppSpacing.medium,
                      ),

                      const Text(
                        'Earned wages can be confirmed '
                        'after the worker is assigned.',
                      ),
                    ],

                    const SizedBox(
                      height: AppSpacing.medium,
                    ),

                    TextFormField(
                      controller: _notesController,
                      enabled: enabled,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                        hintText: 'Work details or instructions',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                      validator: _validateNotes,
                    ),

                    if (_errorMessage != null) ...[
                      const SizedBox(
                        height: AppSpacing.medium,
                      ),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .error,
                        ),
                      ),
                    ],

                    if (controller.isStale) ...[
                      const SizedBox(
                        height: AppSpacing.medium,
                      ),
                      const Text(
                        'Return to the Workers tab and refresh '
                        'before making further changes.',
                      ),
                    ],

                    if (controller.hasPendingPayment) ...[
                      const SizedBox(
                        height: AppSpacing.medium,
                      ),
                      const Text(
                        'Resolve the pending payment before '
                        'editing assignments.',
                      ),
                    ],

                    if (_saving) ...[
                      const SizedBox(
                        height: AppSpacing.medium,
                      ),
                      const LinearProgressIndicator(),
                    ],

                    const SizedBox(
                      height: AppSpacing.large,
                    ),

                    FilledButton.icon(
                      onPressed: enabled ? _save : null,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(
                        _isEditing
                            ? l10n.save
                            : 'Assign worker',
                      ),
                    ),

                    const SizedBox(
                      height: AppSpacing.small,
                    ),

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
}
