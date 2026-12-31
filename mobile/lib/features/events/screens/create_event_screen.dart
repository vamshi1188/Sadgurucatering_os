import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../localization/app_localizations.dart';
import '../../dashboard/services/dashboard_date_range_service.dart';
import '../controllers/event_controller.dart';
import '../models/event.dart';

/// A single form for creation and owner edits. The original event also
/// supplies the update precondition, even if the list refreshes mid-edit.
class CreateEventScreen extends StatefulWidget {
  const CreateEventScreen({
    required this.controller,
    this.onCreated,
    this.event,
    super.key,
  });
  final EventController controller;
  final ValueChanged<Event>? onCreated;
  final Event? event;
  @override
  State<CreateEventScreen> createState() => _CreateEventScreenState();
}

class _CreateEventScreenState extends State<CreateEventScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.event?.title);
  late final _venue = TextEditingController(text: widget.event?.venue);
  late final _guests = TextEditingController(
    text: widget.event?.guestCount.toString(),
  );
  late DateTime? _selected = DateTime.tryParse(widget.event?.eventDate ?? '');
  late final _date = TextEditingController(text: _displayDate);
  String get _displayDate =>
      _selected == null ? '' : dayKey(_selected!).split('-').reversed.join('/');
  bool get _dirty =>
      _title.text != (widget.event?.title ?? '') ||
      _venue.text != (widget.event?.venue ?? '') ||
      _guests.text != (widget.event?.guestCount.toString() ?? '') ||
      (_selected != null && dayKey(_selected!) != widget.event?.eventDate);
  bool _confirming = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _venue, _guests, _date]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cancel() async {
    if (_confirming || widget.controller.isMutating) return;
    final l = AppLocalizations.of(context)!;
    _confirming = true;
    final leave =
        !_dirty ||
        await showDialog<bool>(
              context: context,
              builder: (dialog) => AlertDialog(
                title: Text(l.eventDiscard),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: Text(l.eventKeep),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: Text(l.eventDiscardAction),
                  ),
                ],
              ),
            ) ==
            true;
    _confirming = false;
    if (mounted && leave) Navigator.pop(context);
  }

  Future<void> _pick() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _selected ?? indiaToday(),
      currentDate: indiaToday(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _selected = selected;
      _date.text = _displayDate;
    });
  }

  Future<void> _submit() async {
    final c = widget.controller;
    if (c.isMutating || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final original = widget.event;
    final title = _title.text.trim(),
        venue = _venue.text.trim(),
        date = dayKey(_selected!);
    final guests = int.parse(_guests.text.trim());
    setState(() => _error = null);
    final success = original == null
        ? await c.createEvent(
            title: title,
            eventDate: date,
            venue: venue,
            guestCount: guests,
          )
        : await c.updateEvent(
            original.copyWith(
              title: title,
              eventDate: date,
              venue: venue,
              guestCount: guests,
            ),
          );
    if (!mounted) return;
    final l = AppLocalizations.of(context)!;
    if (!success) {
      final error = c.error;
      setState(
        () => _error = error?.statusCode == 409
            ? l.eventConflict
            : error == null
            ? l.unknownError
            : localizedAppErrorMessage(l, error),
      );
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(original == null ? l.eventCreated : l.eventSaved),
        ),
      );
    if (original == null && widget.onCreated != null) {
      widget.onCreated!(c.selectedEvent!);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final editing = widget.event != null;
    final theme = Theme.of(context);
    String? validate(String? raw, String requiredMessage) {
      final value = raw?.trim() ?? '';
      if (value.isEmpty) return requiredMessage;
      if (value.runes.length > 255 || value.contains('\u0000')) {
        return l.eventInvalidText;
      }
      return null;
    }

    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        _title,
        _venue,
        _guests,
        _date,
      ]),
      builder: (context, _) {
        final busy = widget.controller.isMutating;
        return PopScope(
          canPop: !busy && !_dirty,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _cancel();
          },
          child: Scaffold(
            appBar: AppBar(title: Text(editing ? l.eventEdit : l.createEvent)),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.medium),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.event_note_outlined,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: AppSpacing.small),
                              Expanded(
                                child: Text(
                                  l.eventInformation,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.large),
                          AppTextField(
                            controller: _title,
                            label: l.eventTitle,
                            hint: l.enterEventTitle,
                            enabled: !busy,
                            textInputAction: TextInputAction.next,
                            validator: (v) => validate(v, l.enterEventTitle),
                          ),
                          const SizedBox(height: AppSpacing.medium),
                          TextFormField(
                            key: const ValueKey('event-date-field'),
                            controller: _date,
                            readOnly: true,
                            enabled: !busy,
                            onTap: _pick,
                            decoration: InputDecoration(
                              labelText: l.eventDate,
                              hintText: l.selectEventDate,
                              suffixIcon: const Icon(
                                Icons.calendar_today_outlined,
                              ),
                            ),
                            validator: (_) =>
                                _selected == null ? l.selectEventDate : null,
                          ),
                          const SizedBox(height: AppSpacing.medium),
                          AppTextField(
                            controller: _venue,
                            label: l.venue,
                            hint: l.enterVenue,
                            enabled: !busy,
                            textInputAction: TextInputAction.next,
                            validator: (v) => validate(v, l.enterVenue),
                          ),
                          const SizedBox(height: AppSpacing.medium),
                          AppTextField(
                            controller: _guests,
                            label: l.guests,
                            hint: l.enterGuestCount,
                            enabled: !busy,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            validator: (v) {
                              final raw = v?.trim() ?? '';
                              final n = int.tryParse(raw, radix: 10);
                              return n == null ||
                                      n < 0 ||
                                      n > 2147483647 ||
                                      !RegExp(r'^\d+$').hasMatch(raw)
                                  ? l.invalidGuestCount
                                  : null;
                            },
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: AppSpacing.large),
                          PrimaryButton(
                            label: editing ? l.eventSave : l.createEvent,
                            isLoading: busy,
                            onPressed: editing && !_dirty ? null : _submit,
                          ),
                          const SizedBox(height: AppSpacing.small),
                          TextButton(
                            onPressed: busy ? null : _cancel,
                            child: Text(l.cancel),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
