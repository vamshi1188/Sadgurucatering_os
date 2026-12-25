import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/design/app_colors.dart';
import '../../../localization/app_localizations.dart';
import '../models/analytics.dart';
import '../models/dashboard_period.dart';
import 'dashboard_components.dart';

String metricLabel(AppLocalizations l, Basis basis, Metric m) => switch (m) {
  Metric.income => l.dashRecorded,
  Metric.expenses => basis == Basis.event ? l.dashCosts : l.dashActivityCosts,
  Metric.profit => basis == Basis.event ? l.dashEventProfit : l.dashDifference,
};

class TrendChart extends StatefulWidget {
  const TrendChart(this.report, this.basis, {super.key, this.compact = false});
  final Analytics report;
  final Basis basis;
  final bool compact;
  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  Metric metric = Metric.profit;
  int? selected;

  @override
  void didUpdateWidget(TrendChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report != widget.report) selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final l = AppLocalizations.of(context)!;
    final points = report.trend;
    if (points.isEmpty || report.current.records == 0) {
      return Text(
        l.noFinanceEvents,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    final index = selected ?? points.length - 1;
    final material = MaterialLocalizations.of(context);
    String label(int i) => dateLabel(
      context,
      DateTime.parse(points[i].date),
      pattern: switch (report.bucket) {
        'month' => 'MMM yyyy',
        'year' => 'yyyy',
        _ => 'd MMM yyyy',
      },
    );
    String value(int i) => points[i].amounts[metric]!.formatted;
    void pick(int i) => setState(() => selected = i);
    final name = metricLabel(l, widget.basis, metric);
    final previous = index == 0 ? null : () => pick(index - 1);
    final next = index == points.length - 1 ? null : () => pick(index + 1);
    final color = switch (metric) {
      Metric.income => successColor,
      Metric.expenses => dueColor,
      Metric.profit => successColor,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.compact) ...[
          Wrap(
            spacing: 6,
            children: [
              for (final m in Metric.values)
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(metricLabel(l, widget.basis, m)),
                  selected: m == metric,
                  onSelected: (_) => setState(() => metric = m),
                ),
            ],
          ),
          sectionGap,
        ],
        LayoutBuilder(
          builder: (context, box) {
            void at(Offset local) => pick(
              (local.dx / box.maxWidth * points.length).floor().clamp(
                0,
                points.length - 1,
              ),
            );
            return Semantics(
              label: name,
              value: '${label(index)} · ${value(index)}',
              onDecrease: previous,
              onIncrease: next,
              decreasedValue: previous == null
                  ? null
                  : '${label(index - 1)} · ${value(index - 1)}',
              increasedValue: next == null
                  ? null
                  : '${label(index + 1)} · ${value(index + 1)}',
              child: GestureDetector(
                key: const ValueKey('trend-plot'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => at(details.localPosition),
                onHorizontalDragUpdate: (details) => at(details.localPosition),
                child: CustomPaint(
                  painter: _Plot(points, metric, color, selected),
                  size: Size(box.maxWidth, widget.compact ? 52 : 156),
                ),
              ),
            );
          },
        ),
        if (points.length > 1)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            children: [
              Text(
                label(0),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: secondaryText),
              ),
              Text(
                label(points.length - 1),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: secondaryText),
              ),
            ],
          ),
        if (!widget.compact || selected != null)
          Row(
            children: [
              IconButton(
                tooltip: material.previousPageTooltip,
                onPressed: previous,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      label(index),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      value(index),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: points[index].amounts[metric]!.negative
                            ? AppColors.error
                            : color,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: material.nextPageTooltip,
                onPressed: next,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}

class _Plot extends CustomPainter {
  _Plot(this.points, this.metric, this.color, this.selected);
  final List<TrendPoint> points;
  final Metric metric;
  final Color color;
  final int? selected;
  @override
  void paint(Canvas canvas, Size size) {
    // The API provides all monetary values including deltas. Only coordinates
    // use doubles. Every bucket shares a zero baseline, even for all-loss data.
    final values = [
      for (final p in points) double.parse(p.amounts[metric]!.decimal),
    ];
    final low = values.fold<double>(0, math.min);
    final high = values.fold<double>(0, math.max);
    final scale = (size.height - 8) / (high == low ? 1 : high - low);
    final zero = 4 + high * scale;
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()..color = const Color(0xff968d85),
    );
    final step = size.width / points.length;
    final width = math.min(32.0, step * .74);
    for (var i = 0; i < values.length; i++) {
      final x = (i + .5) * step;
      final amount = values[i];
      final y = zero - amount * scale;
      final active = i == selected;
      final fill = amount < 0 ? AppColors.error : color;
      if (active) {
        canvas.drawRect(
          Rect.fromLTWH(x - step / 2, 0, step, size.height),
          Paint()..color = AppColors.secondary.withValues(alpha: .18),
        );
      }
      if (amount != 0) {
        final rect = Rect.fromLTRB(
          x - width / 2,
          math.min(y, zero),
          x + width / 2,
          math.max(y, zero),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2)),
          Paint()
            ..color = selected == null || active
                ? fill
                : fill.withValues(alpha: .5),
        );
      }
      if (active) {
        canvas.drawCircle(
          Offset(x, y),
          4,
          Paint()..color = AppColors.secondary,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Plot old) =>
      points != old.points || metric != old.metric || selected != old.selected;
}
