import 'package:flutter/material.dart';

import '../../../localization/app_localizations.dart';
import '../models/event.dart';
import '../models/event_query.dart';
import 'event_actions.dart';
import 'event_card.dart';

class EventList extends StatelessWidget {
  const EventList({
    required this.events,
    required this.today,
    required this.query,
    required this.canEdit,
    required this.onAction,
    super.key,
  });
  final List<Event> events;
  final DateTime today;
  final EventQuery query;
  final bool canEdit;
  final void Function(Event, EventAction)? onAction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final labels = {
      EventGroup.running: l.eventRunningGroup,
      EventGroup.overdue: l.eventOverdue,
      EventGroup.today: l.today,
      EventGroup.tomorrow: l.tomorrow,
      EventGroup.upcoming: l.upcomingEvents,
      EventGroup.completed: l.eventCompletedGroup,
    };
    return SliverList.builder(
      itemCount: events.length,
      itemBuilder: (context, index) {
        final event = events[index];
        final group = query.group(event, today);
        return Column(
          key: ValueKey(event.id),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (group != null &&
                (index == 0 || query.group(events[index - 1], today) != group))
              Padding(
                padding: const EdgeInsets.only(bottom: 10, top: 4),
                child: Semantics(
                  header: true,
                  child: Text(
                    labels[group]!,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            EventCard(
              event: event,
              today: today,
              canEdit: canEdit,
              onAction: onAction == null
                  ? null
                  : (action) => onAction!(event, action),
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }
}
