import 'package:flutter/material.dart';

import '../../../core/design/app_colors.dart';
import '../../../localization/app_localizations.dart';
import '../models/schedule.dart';
import '../services/dashboard_date_range_service.dart';
import 'dashboard_components.dart';

class EventRow extends StatelessWidget {
  const EventRow(this.event, this.onTap, {super.key});
  final ScheduledEvent event;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final status = switch (event.status) {
      'upcoming' => l.upcoming,
      'running' => l.running,
      'completed' => l.completed,
      _ => event.status,
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${dateLabel(context, DateTime.parse(event.date))} · $status',
                    style: text.labelMedium?.copyWith(color: AppColors.primary),
                  ),
                  Text(
                    event.title,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text('${event.venue} · ${l.guests} ${count(event.guests)}'),
                  Text(
                    '${l.dashRegular} ${count(event.regular)} · ${l.dashServing} ${count(event.serving)}',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: secondaryText),
          ],
        ),
      ),
    );
  }
}

class CalendarGrid extends StatelessWidget {
  const CalendarGrid(
    this.start,
    this.markers,
    this.onTap, {
    super.key,
    this.selected,
  });
  final DateTime start;
  final Map<String, DayCount> markers;
  final ValueChanged<DateTime> onTap;
  final DateTime? selected;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final month = selected != null;
    final first = month ? start.weekday - 1 : 0;
    final length = month
        ? DateUtils.getDaysInMonth(start.year, start.month)
        : 7;
    final today = indiaToday();
    Widget cell(int index) {
      if (index < 0 || index >= length) return const SizedBox.shrink();
      final day = start.add(Duration(days: index));
      final key = dayKey(day);
      final amount = markers[key]?.events ?? 0;
      final active = day == selected;
      return Semantics(
        selected: active,
        button: true,
        label: '${dateLabel(context, day)} · ${l.totalEvents} ${count(amount)}',
        child: ExcludeSemantics(
          child: Material(
            color: active
                ? AppColors.primary
                : day == today
                ? const Color(0xFFF9EBCB)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: ValueKey('date-$key'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => onTap(day),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${day.day}',
                        style: TextStyle(
                          fontWeight: amount > 0
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: active ? Colors.white : AppColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: amount > 0
                            ? (active ? AppColors.secondary : AppColors.primary)
                            : Colors.transparent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            for (int i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      dateLabel(
                        context,
                        start.add(Duration(days: i - first)),
                        pattern: 'EEE',
                      ),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (int row = 0; row < first + length; row += 7)
          Row(
            children: [
              for (int i = 0; i < 7; i++)
                Expanded(child: cell(row + i - first)),
            ],
          ),
      ],
    );
  }
}
