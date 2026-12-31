import 'package:flutter/material.dart';

import '../../../core/errors/app_error_localization.dart';
import '../../../localization/app_localizations.dart';
import '../../dashboard/widgets/dashboard_components.dart' show dateLabel;
import '../controllers/event_controller.dart';
import '../models/event.dart';
import '../models/event_status.dart';
import '../screens/create_event_screen.dart';

extension EventPresentation on EventStatus {
  String label(AppLocalizations l) => switch (this) {
    EventStatus.upcoming => l.upcoming,
    EventStatus.running => l.running,
    EventStatus.completed => l.completed,
  };
  Color color(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (this) {
      EventStatus.upcoming =>
        dark ? Colors.blue.shade200 : Colors.blue.shade900,
      EventStatus.running =>
        dark ? Colors.orange.shade200 : const Color(0xff92400e),
      EventStatus.completed =>
        dark ? Colors.green.shade200 : const Color(0xff11654b),
    };
  }

  List<EventAction> get transitions => switch (this) {
    EventStatus.upcoming => [EventAction.start],
    EventStatus.running => [EventAction.complete, EventAction.back],
    EventStatus.completed => [EventAction.reopen],
  };
}

enum EventAction {
  view(Icons.open_in_new_rounded),
  edit(Icons.edit_outlined),
  start(Icons.play_arrow_rounded, EventStatus.running),
  complete(Icons.check_circle_outline, EventStatus.completed),
  back(Icons.undo_rounded, EventStatus.upcoming),
  reopen(Icons.restart_alt_rounded, EventStatus.running),
  delete(Icons.delete_outline_rounded);

  const EventAction(this.icon, [this.target]);
  final IconData icon;
  final EventStatus? target;
  String label(AppLocalizations l) => switch (this) {
    view => l.eventView,
    edit => l.eventEdit,
    start => l.startEvent,
    complete => l.completeEvent,
    back => l.eventMoveBack,
    reopen => l.eventReopen,
    delete => l.deleteEvent,
  };
}

class EventMenu extends StatelessWidget {
  const EventMenu(
    this.event, {
    required this.canEdit,
    required this.onSelected,
    this.workspace = false,
    super.key,
  });
  final Event event;
  final bool canEdit, workspace;
  final ValueChanged<EventAction>? onSelected;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return PopupMenuButton<EventAction>(
      tooltip: l.eventManage(event.title),
      enabled: onSelected != null,
      icon: const Icon(Icons.more_vert),
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final action in [
          if (!workspace) EventAction.view,
          if (canEdit) ...[
            EventAction.edit,
            ...event.status.transitions,
            EventAction.delete,
          ],
        ])
          PopupMenuItem(
            value: action,
            child: Row(
              children: [
                Icon(
                  action.icon,
                  color: action == EventAction.delete
                      ? Theme.of(context).colorScheme.error
                      : null,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    action.label(l),
                    style: action == EventAction.delete
                        ? TextStyle(color: Theme.of(context).colorScheme.error)
                        : null,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

Future<void> manageEvent(
  BuildContext context,
  EventController controller,
  Event event,
  EventAction action, {
  required bool canEdit,
  ValueChanged<Event>? view,
  bool workspace = false,
}) async {
  if (controller.isMutating) return;
  if (action == EventAction.view) {
    view?.call(event);
    return;
  }
  if (!canEdit) return;
  if (action == EventAction.edit) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CreateEventScreen(controller: controller, event: event),
      ),
    );
    return;
  }
  final l = AppLocalizations.of(context)!;
  final deleting = action == EventAction.delete;
  final label = action.label(l);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(l.eventConfirm(label)),
      content: Text(
        deleting
            ? l.eventDeleteWarning(
                dateLabel(context, DateTime.parse(event.eventDate)),
                event.title,
              )
            : l.eventTransition(event.title, action.target!.label(l)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(l.cancel),
        ),
        FilledButton(
          style: deleting
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(label),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted || controller.isMutating) return;
  final ok = deleting
      ? await controller.deleteEvent(event.id)
      : await controller.updateStatus(event.id, action.target!);
  if (!context.mounted) return;
  final error = controller.error;
  final message = ok
      ? (deleting ? l.eventDeleted : l.eventSaved)
      : error?.statusCode == 409
      ? (deleting ? l.eventProtected : l.eventConflict)
      : error?.statusCode == null
      ? (deleting ? l.errorDeletingEvent : l.errorUpdatingEventStatus)
      : localizedAppErrorMessage(l, error!);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  if (ok &&
      deleting &&
      workspace &&
      ModalRoute.of(context)?.isCurrent == true) {
    Navigator.of(context).pop();
  }
}
