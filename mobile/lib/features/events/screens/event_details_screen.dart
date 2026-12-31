import 'package:flutter/material.dart';

import '../widgets/event_actions.dart';

import '../widgets/event_overview.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/event_controller.dart';
import '../models/event.dart';

import '../../income/controllers/income_controller.dart';
import '../../income/screens/create_income_screen.dart';
import '../../income/screens/income_list_screen.dart';
import '../../expenses/controllers/expense_controller.dart';
import '../../expenses/screens/create_expense_screen.dart';
import '../../expenses/screens/expense_list_screen.dart';
import '../../profitability/controllers/profitability_controller.dart';
import '../../profitability/screens/profitability_screen.dart';
import '../../workers/controllers/worker_controller.dart';
import '../../workers/controllers/event_worker_controller.dart';
import '../../workers/models/worker.dart';
import '../../workers/screens/event_workers_screen.dart';
import '../../workers/screens/worker_directory_screen.dart';
import '../../workers/screens/worker_assignment_screen.dart';
import '../../workers/screens/worker_payment_screen.dart';
import '../../workers/screens/worker_payment_history_screen.dart';

class EventWorkspaceScreen extends StatefulWidget {
  const EventWorkspaceScreen({
    required this.controller,
    required this.eventId,
    this.canEdit = true,
    this.startOnWorkers = false,
    this.incomeController,
    this.expenseController,
    this.profitabilityController,
    this.eventWorkerController,
    super.key,
  });

  final EventController controller;
  final int eventId;
  final bool canEdit;
  final bool startOnWorkers;
  final IncomeController? incomeController;
  final ExpenseController? expenseController;
  final ProfitabilityController? profitabilityController;
  final EventWorkerController? eventWorkerController;

  @override
  State<EventWorkspaceScreen> createState() => _EventWorkspaceScreenState();
}

typedef EventDetailsScreen = EventWorkspaceScreen;

class _EventWorkspaceScreenState extends State<EventWorkspaceScreen> {
  int _selectedModule = 0;

  bool get _canChangeWorkers {
    final controller = widget.eventWorkerController;

    return widget.canEdit &&
        controller != null &&
        controller.hasLoaded &&
        !controller.isBusy &&
        !controller.isStale &&
        !controller.hasPendingPayment;
  }

  Future<void> _openAssignWorker() async {
    final controller = widget.eventWorkerController;

    if (controller == null || !_canChangeWorkers) {
      return;
    }

    final directoryController = WorkerController(controller.service);

    final worker = await Navigator.of(context).push<Worker>(
      MaterialPageRoute<Worker>(
        builder: (context) => WorkerDirectoryScreen(
          controller: directoryController,
          canEdit: widget.canEdit,
          selectionMode: true,
          excludedWorkerIds: controller.workers
              .map((worker) => worker.workerId)
              .toSet(),
        ),
      ),
    );

    if (!mounted ||
        worker == null ||
        !_canChangeWorkers ||
        controller.isWorkerAssigned(worker.id)) {
      return;
    }

    final result = await Navigator.of(context).push<EventWorker>(
      MaterialPageRoute<EventWorker>(
        builder: (context) => WorkerAssignmentScreen(
          controller: controller,
          canEdit: widget.canEdit,
          worker: worker,
        ),
      ),
    );

    if (mounted && result != null) {
      _showWorkerMessage(AppLocalizations.of(context)!.workAssignedSuccess);
    }
  }

  Future<void> _openEditWorker(EventWorker assignment) async {
    final controller = widget.eventWorkerController;

    if (controller == null || !_canChangeWorkers) {
      return;
    }

    final currentAssignment = controller.findAssignment(assignment.id);

    if (currentAssignment == null) {
      return;
    }

    final result = await Navigator.of(context).push<EventWorker>(
      MaterialPageRoute<EventWorker>(
        builder: (context) => WorkerAssignmentScreen(
          controller: controller,
          canEdit: widget.canEdit,
          assignment: currentAssignment,
        ),
      ),
    );

    if (mounted && result != null) {
      _showWorkerMessage(AppLocalizations.of(context)!.workEditedSuccess);
    }
  }

  Future<void> _openWorkerPayment(EventWorker assignment) async {
    final controller = widget.eventWorkerController;

    if (controller == null || !_canChangeWorkers) {
      return;
    }

    final currentAssignment = controller.findAssignment(assignment.id);

    if (currentAssignment == null || !currentAssignment.canRecordPayment) {
      return;
    }

    final payment = await Navigator.of(context).push<WorkerPayment>(
      MaterialPageRoute<WorkerPayment>(
        builder: (context) => WorkerPaymentScreen(
          controller: controller,
          canEdit: widget.canEdit,
          assignment: currentAssignment,
        ),
      ),
    );

    if (mounted && payment != null) {
      _showWorkerMessage(AppLocalizations.of(context)!.workSuccess);
    }
  }

  Future<void> _openWorkerPayments(EventWorker assignment) async {
    final controller = widget.eventWorkerController;

    if (controller == null || controller.isBusy) {
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => WorkerPaymentHistoryScreen(
          controller: controller,
          assignment: assignment,
        ),
      ),
    );
  }

  void _showWorkerMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    widget.incomeController?.dispose();
    widget.expenseController?.dispose();
    widget.profitabilityController?.dispose();
    widget.eventWorkerController?.dispose();
    super.dispose();
  }

  Future<void> _openCreateIncome() async {
    final incomeController = widget.incomeController;
    if (incomeController == null) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => CreateIncomeScreen(
          controller: incomeController,
          onCreated: widget.canEdit ? () => Navigator.of(context).pop() : null,
        ),
      ),
    );
  }

  Future<void> _openCreateExpense() async {
    final expenseController = widget.expenseController;
    if (expenseController == null) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => CreateExpenseScreen(
          controller: expenseController,
          onCreated: widget.canEdit ? () => Navigator.of(context).pop() : null,
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedModule = widget.startOnWorkers ? 4 : 0;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      widget.controller.selectEvent(widget.eventId);
    });
  }

  void _action(Event event, EventAction action) {
    manageEvent(
      context,
      widget.controller,
      event,
      action,
      canEdit: widget.canEdit,
      workspace: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = widget.controller;
    final tabs = [
      (l.eventOverview, Icons.dashboard_outlined, true),
      (l.income, Icons.trending_up_rounded, widget.incomeController != null),
      (
        l.expenses,
        Icons.receipt_long_outlined,
        widget.expenseController != null,
      ),
      (
        l.profitability,
        Icons.insights_outlined,
        widget.profitabilityController != null,
      ),
      (l.workers, Icons.groups_outlined, widget.eventWorkerController != null),
    ];
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final event = c.selectedEvent?.id == widget.eventId
            ? c.selectedEvent
            : null;
        final error = c.detailError;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              event == null || _selectedModule == 0
                  ? l.eventWorkspace
                  : event.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (event != null && widget.canEdit)
                EventMenu(
                  event,
                  canEdit: true,
                  workspace: true,
                  onSelected: c.isMutating ? null : (a) => _action(event, a),
                ),
            ],
          ),
          body: SafeArea(
            child: event == null
                ? error == null
                      ? LoadingView(message: l.loading)
                      : ErrorView(
                          message: localizedAppErrorMessage(l, error),
                          retryLabel: l.retry,
                          onRetry: error.retryable
                              ? () => c.selectEvent(widget.eventId)
                              : null,
                        )
                : Column(
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.small,
                        ),
                        child: Row(
                          children: [
                            for (final (index, tab) in tabs.indexed)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  avatar: Icon(tab.$2, size: 18),
                                  showCheckmark: false,
                                  label: Text(tab.$1),
                                  selected: _selectedModule == index,
                                  onSelected: tab.$3
                                      ? (_) => setState(
                                          () => _selectedModule = index,
                                        )
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (c.isMutating) const LinearProgressIndicator(),
                      if (error != null)
                        TextButton.icon(
                          onPressed: () => c.selectEvent(widget.eventId),
                          icon: const Icon(Icons.refresh),
                          label: Text(l.eventStale),
                        ),
                      Expanded(child: _module(event)),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _module(Event event) {
    if (_selectedModule == 1 && widget.incomeController != null) {
      return IncomeListScreen(
        controller: widget.incomeController!,
        onAddIncome: widget.canEdit ? _openCreateIncome : null,
        canEdit: widget.canEdit,
      );
    }

    if (_selectedModule == 2 && widget.expenseController != null) {
      return ExpenseListScreen(
        controller: widget.expenseController!,
        onAddExpense: widget.canEdit ? _openCreateExpense : null,
        canEdit: widget.canEdit,
      );
    }

    if (_selectedModule == 3 && widget.profitabilityController != null) {
      return ProfitabilityScreen(controller: widget.profitabilityController!);
    }

    if (_selectedModule == 4 && widget.eventWorkerController != null) {
      return EventWorkersScreen(
        controller: widget.eventWorkerController!,
        canEdit: widget.canEdit,
        onAssignWorker: widget.canEdit ? _openAssignWorker : null,
        onEditAssignment: widget.canEdit ? _openEditWorker : null,
        onRecordPayment: widget.canEdit ? _openWorkerPayment : null,
        onViewPayments: _openWorkerPayments,
      );
    }

    return EventOverview(
      event: event,
      controller: widget.controller,
      workers: widget.eventWorkerController,
      profit: widget.profitabilityController,
      onAction: widget.canEdit && !widget.controller.isMutating
          ? (action) => _action(event, action)
          : null,
    );
  }
}
