import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/design/app_colors.dart';
import '../../../core/errors/app_error_localization.dart';
import '../../../localization/app_localizations.dart';
import '../controllers/dashboard_controller.dart';
import '../models/dashboard_date_range.dart';
import '../models/dashboard_period.dart';
import '../services/dashboard_date_range_service.dart';

const successColor = Color(0xFF11654B);
const dueColor = Color(0xFF92400E);
const secondaryText = Color(0xFF625B57);
const sectionGap = SizedBox(height: 16);

String count(int number) => NumberFormat.decimalPattern('en_IN').format(number);
String dateLabel(BuildContext context, DateTime day, {String? pattern}) =>
    DateFormat(
      pattern ?? 'd MMM yyyy',
      Localizations.localeOf(context).languageCode,
    ).format(day);
String rangeLabel(BuildContext context, DashboardDateRange range) {
  final start = dateLabel(context, DateTime.parse(range.from));
  return range.from == range.to
      ? start
      : '$start – ${dateLabel(context, DateTime.parse(range.to))}';
}

String percent(String? value) => value == null ? '—' : '$value%';

Future<DashboardDateRange?> chooseRange(
  BuildContext context, {
  bool calendar = false,
}) async {
  final selected = await showDateRangePicker(
    context: context,
    firstDate: DateTime(1900),
    lastDate: DateTime(2100, 12, 31),
    currentDate: indiaToday(),
  );
  if (selected == null || !context.mounted) return null;
  if (calendar &&
      DateTime.utc(selected.end.year, selected.end.month, selected.end.day)
              .difference(
                DateTime.utc(
                  selected.start.year,
                  selected.start.month,
                  selected.start.day,
                ),
              )
              .inDays >=
          366) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.dashMaxDays)),
    );
    return null;
  }
  return days(selected.start, selected.end);
}

class ReportMenu<T> extends StatelessWidget {
  const ReportMenu(
    this.options,
    this.selected,
    this.onSelected, {
    super.key,
    this.icon = Icons.date_range_outlined,
    this.label,
  });
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final IconData icon;
  final String? label;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: label ?? AppLocalizations.of(context)!.workPeriod,
    initialValue: selected,
    onSelected: onSelected,
    itemBuilder: (_) => [
      for (final e in options.entries)
        PopupMenuItem(value: e.key, child: Text(e.value)),
    ],
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: const Color(0xfffcf1ed),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              options[selected]!,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: AppColors.primary),
            ),
          ),
          const Icon(Icons.expand_more, size: 20, color: AppColors.primary),
        ],
      ),
    ),
  );
}

class PeriodMenu extends StatelessWidget {
  const PeriodMenu(this.filter, this.onChange, {super.key});
  final ReportFilter filter;
  final ValueChanged<ReportFilter> onChange;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ReportMenu<FinancialPeriod>(
      {
        FinancialPeriod.today: l.today,
        FinancialPeriod.yesterday: l.dashYesterday,
        FinancialPeriod.thisWeek: l.thisWeek,
        FinancialPeriod.lastWeek: l.lastWeek,
        FinancialPeriod.thisMonth: l.thisMonth,
        FinancialPeriod.lastMonth: l.lastMonth,
        FinancialPeriod.thisYear: l.thisYear,
        FinancialPeriod.lastYear: l.lastYear,
        FinancialPeriod.financialYear: l.dashFY,
        FinancialPeriod.allTime: l.allTime,
        FinancialPeriod.custom: l.customRange,
      },
      filter.period,
      (period) async {
        if (period == FinancialPeriod.custom) {
          final range = await chooseRange(context);
          if (range != null && context.mounted) {
            onChange((period: period, custom: range));
          }
        } else {
          onChange((period: period, custom: null));
        }
      },
    );
  }
}

/// Owns its loading state independently of the surrounding page.
class SectionBody<T> extends StatelessWidget {
  const SectionBody(this.section, this.retry, this.builder, {super.key});
  final DashboardSection<T> section;
  final VoidCallback retry;
  final Widget Function(T) builder;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: section,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (section.loading) ...[
            LinearProgressIndicator(semanticsLabel: l.loading),
            if (section.stale)
              Text(
                l.dashRefreshing,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
          ],
          if (section.error case final error?) ...[
            Text(
              localizedAppErrorMessage(l, error),
              style: const TextStyle(color: AppColors.error),
            ),
            if (section.stale) Text(l.workStale),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: retry,
                icon: const Icon(Icons.refresh),
                label: Text(l.retry),
              ),
            ),
          ],
          if (section.data case final value?) builder(value),
        ],
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({
    required this.title,
    required this.icon,
    required this.children,
    this.action,
    super.key,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: Color(0xFFEDE7DE)),
    ),
    color: Colors.white,
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: AppColors.primary, size: 22),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
              ?action,
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

class InfoLine extends StatelessWidget {
  const InfoLine(this.label, this.value, {super.key, this.color, this.onTap});
  final String label, value;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: onTap == null ? 5 : 10),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(label, style: const TextStyle(color: secondaryText)),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    ),
  );
}

/// Flexible, variable-height columns allow long Telugu labels and larger
/// accessibility text to reflow without cropping values.
class FlowGrid extends StatelessWidget {
  const FlowGrid(
    this.children, {
    super.key,
    this.maxColumns = 2,
    this.minWidth = 128,
  });
  final int maxColumns;
  final double minWidth;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = minWidth * MediaQuery.textScalerOf(context).scale(14) / 14;
      final capacity = ((box.maxWidth + 8) / (width + 8)).floor();
      final columns = capacity >= 4 && maxColumns >= 4
          ? 4
          : capacity >= 2
          ? 2
          : 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int first = 0; first < children.length; first += columns) ...[
            if (first > 0) const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (
                    int i = first;
                    i < first + columns && i < children.length;
                    i++
                  ) ...[
                    if (i != first) const SizedBox(width: 8),
                    Expanded(child: children[i]),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class Figure extends StatelessWidget {
  const Figure(this.label, this.value, {super.key, this.color, this.onTap});
  final String label, value;
  final Color? color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xfff8f6f2),
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: secondaryText),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700, color: color),
            ),
          ],
        ),
      ),
    ),
  );
}
