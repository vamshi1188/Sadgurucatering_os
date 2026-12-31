import 'package:flutter/material.dart';

import '../../../core/design/app_radii.dart';
import '../../../core/design/app_spacing.dart';
import '../../../localization/app_localizations.dart';
import '../../dashboard/services/dashboard_date_range_service.dart';
import '../../dashboard/widgets/dashboard_components.dart'
    show count, dateLabel;
import '../models/event.dart';
import '../models/event_status.dart';
import 'event_actions.dart';

class EventBadge extends StatelessWidget {
  const EventBadge(this.status, {super.key});
  final EventStatus status;
  @override
  Widget build(BuildContext context) {
    final color = status.color(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        status.label(AppLocalizations.of(context)!),
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

class EventCard extends StatelessWidget {
  const EventCard({
    required this.event,
    required this.today,
    required this.canEdit,
    required this.onAction,
    super.key,
  });
  final Event event;
  final DateTime today;
  final bool canEdit;
  final ValueChanged<EventAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context), colors = theme.colorScheme;
    final date = DateTime.parse(event.eventDate);
    final relative = event.eventDate == dayKey(today)
        ? l.today
        : event.eventDate == dayKey(today.add(const Duration(days: 1)))
        ? l.tomorrow
        : '${date.year}';
    final color = event.status.color(context);
    final narrow =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 20;
    Widget detail(IconData icon, String value) => Row(
      children: [
        Icon(icon, size: 17, color: colors.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.large),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: InkWell(
              onTap: onAction == null
                  ? null
                  : () => onAction!(EventAction.view),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 0, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: MediaQuery.textScalerOf(context).scale(14) > 20
                          ? 78
                          : narrow
                          ? 54
                          : 62,
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 3,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(AppRadii.medium),
                      ),
                      child: Column(
                        children: [
                          Text(
                            dateLabel(
                              context,
                              date,
                              pattern: 'MMM',
                            ).toUpperCase(),
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          Text(
                            '${date.day}',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                          Text(
                            dateLabel(context, date, pattern: 'EEE'),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: color,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: narrow ? 8 : 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          detail(Icons.place_outlined, event.venue),
                          const SizedBox(height: 4),
                          detail(
                            Icons.people_outline_rounded,
                            l.eventGuests(count(event.guestCount)),
                          ),
                          const SizedBox(height: AppSpacing.small),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              EventBadge(event.status),
                              Text(
                                relative,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Column(
            children: [
              EventMenu(event, canEdit: canEdit, onSelected: onAction),
              IconButton(
                tooltip: l.eventView,
                onPressed: onAction == null
                    ? null
                    : () => onAction!(EventAction.view),
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
