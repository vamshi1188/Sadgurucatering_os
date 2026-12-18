import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/worker_controller.dart';
import '../models/worker.dart';

class WorkerDirectoryScreen extends StatefulWidget {
  const WorkerDirectoryScreen({
    required this.controller,
    required this.canEdit,
    this.selectionMode = false,
    this.excludedWorkerIds = const {},
    super.key,
  });

  final WorkerController controller;
  final bool canEdit;

  // Allows this screen to be reused as an event worker picker.
  final bool selectionMode;
  final Set<int> excludedWorkerIds;

  @override
  State<WorkerDirectoryScreen> createState() => _WorkerDirectoryScreenState();
}

class _WorkerDirectoryScreenState extends State<WorkerDirectoryScreen> {
  late final TextEditingController _searchController;

  WorkerController get controller => widget.controller;

  @override
  void initState() {
    super.initState();

    _searchController = TextEditingController(text: controller.search);

    controller.load(
      activeOnly: widget.selectionMode ? true : controller.activeOnly,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    controller.dispose();

    super.dispose();
  }

  Future<void> _openForm({Worker? worker}) async {
    if (!widget.canEdit || controller.isBusy) {
      return;
    }

    final saved = await showDialog<Worker>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _WorkerFormDialog(controller: controller, worker: worker),
    );

    if (!mounted || saved == null) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            worker == null
                ? 'Worker registered successfully'
                : 'Worker updated successfully',
          ),
        ),
      );
  }

  void _search() {
    FocusScope.of(context).unfocus();

    controller.searchWorkers(_searchController.text);
  }

  void _clearSearch() {
    _searchController.clear();
    controller.searchWorkers('');
  }

  bool _canSelect(Worker worker) {
    return widget.selectionMode &&
        worker.active &&
        !widget.excludedWorkerIds.contains(worker.id) &&
        !controller.isBusy &&
        !controller.isStale;
  }

  void _selectWorker(Worker worker) {
    if (_canSelect(worker)) {
      Navigator.of(context).pop(worker);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(
              widget.selectionMode ? 'Select worker' : 'Worker directory',
            ),
            actions: [
              IconButton(
                tooltip: l10n.retry,
                onPressed: controller.isBusy ? null : controller.refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          floatingActionButton: widget.canEdit
              ? FloatingActionButton.extended(
                  onPressed: controller.isBusy ? null : () => _openForm(),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Add worker'),
                )
              : null,
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.medium),
                  child: TextField(
                    controller: _searchController,
                    enabled: !controller.isMutating,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    decoration: InputDecoration(
                      labelText: 'Search workers',
                      hintText: 'Enter worker name',
                      prefixIcon: IconButton(
                        onPressed: controller.isMutating ? null : _search,
                        icon: const Icon(Icons.search),
                      ),
                      suffixIcon: IconButton(
                        onPressed: controller.isMutating ? null : _clearSearch,
                        icon: const Icon(Icons.clear),
                      ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),

                if (!widget.selectionMode)
                  SwitchListTile(
                    title: const Text('Active workers only'),
                    value: controller.activeOnly,
                    onChanged: controller.isMutating
                        ? null
                        : (value) {
                            controller.setActiveOnly(value);
                          },
                  ),

                if (controller.isBusy) const LinearProgressIndicator(),

                Expanded(child: _buildDirectory(context)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDirectory(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final error = controller.error;

    if (controller.isLoading && controller.isEmpty) {
      return LoadingView(message: l10n.loading);
    }

    if (error != null && controller.isEmpty) {
      return ErrorView(
        message: localizedAppErrorMessage(l10n, error),
        retryLabel: l10n.retry,
        onRetry: controller.isBusy ? null : controller.retry,
      );
    }

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.medium,
          AppSpacing.small,
          AppSpacing.medium,
          100,
        ),
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.medium),
              child: Text(
                localizedAppErrorMessage(l10n, error),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),

          if (controller.isStale && controller.hasLoaded)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.medium),
              child: Text(
                'Worker information may be outdated. '
                'Refresh to get the latest records.',
              ),
            ),

          Text(
            '${controller.workers.length} workers',
            style: Theme.of(context).textTheme.titleMedium,
          ),

          const SizedBox(height: AppSpacing.medium),

          if (controller.workers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.extraLarge),
              child: Column(
                children: [
                  Icon(Icons.groups_outlined, size: 56),
                  SizedBox(height: AppSpacing.medium),
                  Text('No workers found'),
                ],
              ),
            ),

          for (final worker in controller.workers)
            _WorkerCard(
              worker: worker,
              alreadyAssigned:
                  widget.selectionMode &&
                  widget.excludedWorkerIds.contains(worker.id),
              onSelect: _canSelect(worker) ? () => _selectWorker(worker) : null,
              onEdit:
                  widget.canEdit && !controller.isBusy && !controller.isStale
                  ? () => _openForm(worker: worker)
                  : null,
            ),
        ],
      ),
    );
  }
}

class _WorkerCard extends StatelessWidget {
  const _WorkerCard({
    required this.worker,
    required this.alreadyAssigned,
    this.onSelect,
    this.onEdit,
  });

  final Worker worker;
  final bool alreadyAssigned;
  final VoidCallback? onSelect;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.small),
      child: ListTile(
        contentPadding: const EdgeInsets.all(AppSpacing.medium),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(
            Icons.person_outline,
            color: theme.colorScheme.onPrimaryContainer,
          ),
        ),
        title: Text(
          worker.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (worker.defaultRole != null) Text(worker.defaultRole!),

            if (worker.phone != null) Text(worker.phone!),

            const SizedBox(height: AppSpacing.small),

            Text(
              alreadyAssigned
                  ? 'Already assigned'
                  : worker.active
                  ? l10n.active
                  : l10n.inactive,
              style: TextStyle(
                color: worker.active && !alreadyAssigned
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        onTap: onSelect ?? onEdit,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onEdit != null)
              IconButton(
                tooltip: 'Edit worker',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),

            if (onSelect != null)
              IconButton(
                tooltip: 'Select worker',
                onPressed: onSelect,
                icon: const Icon(Icons.check_circle_outline),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkerFormDialog extends StatefulWidget {
  const _WorkerFormDialog({required this.controller, this.worker});

  final WorkerController controller;
  final Worker? worker;

  @override
  State<_WorkerFormDialog> createState() => _WorkerFormDialogState();
}

class _WorkerFormDialogState extends State<_WorkerFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _roleController;

  late bool _active;

  bool _saving = false;
  String? _errorMessage;

  bool get _isEditing => widget.worker != null;

  @override
  void initState() {
    super.initState();

    _nameController = TextEditingController(text: widget.worker?.name ?? '');

    _phoneController = TextEditingController(text: widget.worker?.phone ?? '');

    _roleController = TextEditingController(
      text: widget.worker?.defaultRole ?? '',
    );

    _active = widget.worker?.active ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _roleController.dispose();

    super.dispose();
  }

  String? _validateText(
    String? value, {
    required int maximumLength,
    bool requiredField = false,
  }) {
    final text = value?.trim() ?? '';

    if (requiredField && text.isEmpty) {
      return 'This field is required';
    }

    if (text.runes.length > maximumLength) {
      return 'Maximum $maximumLength characters allowed';
    }

    return null;
  }

  String? _optionalText(String value) {
    final text = value.trim();

    return text.isEmpty ? null : text;
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    final name = _nameController.text.trim();
    final phone = _optionalText(_phoneController.text);
    final role = _optionalText(_roleController.text);

    final Worker? saved;

    if (_isEditing) {
      saved = await widget.controller.updateWorker(
        workerId: widget.worker!.id,
        name: name,
        active: _active,
        phone: phone,
        defaultRole: role,
      );
    } else {
      saved = await widget.controller.createWorker(
        name: name,
        phone: phone,
        defaultRole: role,
      );
    }

    if (!mounted) {
      return;
    }

    if (saved != null) {
      Navigator.of(context).pop(saved);
      return;
    }

    final error = widget.controller.error;

    setState(() {
      _saving = false;

      _errorMessage = error == null
          ? 'Unable to save worker. Please try again.'
          : localizedAppErrorMessage(l10n, error);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(_isEditing ? 'Edit worker' : 'Add worker'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _nameController,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Worker name',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => _validateText(
                      value,
                      maximumLength: 150,
                      requiredField: true,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.medium),

                  TextFormField(
                    controller: _phoneController,
                    enabled: !_saving,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Phone number (optional)',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        _validateText(value, maximumLength: 30),
                  ),

                  const SizedBox(height: AppSpacing.medium),

                  TextFormField(
                    controller: _roleController,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Default role (optional)',
                      hintText: 'Cook, helper, driver',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        _validateText(value, maximumLength: 80),
                  ),

                  if (_isEditing)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.active),
                      subtitle: const Text(
                        'Inactive workers cannot be assigned '
                        'to new events.',
                      ),
                      value: _active,
                      onChanged: _saving
                          ? null
                          : (value) {
                              setState(() {
                                _active = value;
                              });
                            },
                    ),

                  if (_errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.medium),
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),

                  if (_saving)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.medium),
                      child: LinearProgressIndicator(),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}
