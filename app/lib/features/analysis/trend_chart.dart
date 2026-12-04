import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/chart_colors.dart';
import '../../core/money.dart';

/// One period's pair of bars.
class TrendGroup {
  const TrendGroup({required this.label, required this.income, required this.spent});
  final String label;
  final int income;
  final int spent;
}

/// Income vs spending for the last few periods, as grouped bars on one axis.
/// Tapping a group selects that period.
///
/// Drawn with a CustomPainter: Flutter hands us a Canvas and the size, and we
/// draw lines, rectangles and text on it ourselves. That keeps the app free
/// of a chart package and gives full control over the details.
class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.groups, required this.selected, required this.onSelect});

  final List<TrendGroup> groups;
  final int selected;
  final ValueChanged<int> onSelect;

  static const double _left = 48, _bottom = 22, _top = 8;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final summary = [for (final g in groups) '${g.label}: in ${Money.format(g.income)}, spent ${Money.format(g.spent)}']
        .join('; ');
    return Semantics(
      label: 'Income and spending by period. $summary',
      child: SizedBox(
        height: 180,
        child: LayoutBuilder(
          builder: (context, box) => GestureDetector(
            // The whole column of a period is the tap target, not just its
            // thin bars, so it's easy to hit with a finger.
            onTapUp: (d) {
              final w = (box.maxWidth - _left) / groups.length;
              final i = ((d.localPosition.dx - _left) / w).floor();
              if (i >= 0 && i < groups.length) onSelect(i);
            },
            child: CustomPaint(
              size: Size(box.maxWidth, 180),
              painter: _TrendPainter(
                groups: groups,
                selected: selected,
                grid: t.colorScheme.outlineVariant,
                // Text drawn on a Canvas doesn't inherit the app's font;
                // pass the theme's style so axis labels match everything else.
                labelStyle: t.textTheme.labelSmall ?? const TextStyle(fontSize: 11),
                axisText: t.colorScheme.onSurfaceVariant,
                strongText: t.colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.groups,
    required this.selected,
    required this.grid,
    required this.axisText,
    required this.strongText,
    required this.labelStyle,
  });

  final List<TrendGroup> groups;
  final int selected;
  final Color grid, axisText, strongText;
  final TextStyle labelStyle;

  /// Rounds the top of the scale up to 1, 2 or 5 × a power of ten, so the
  /// gridline labels are round numbers.
  static int _niceMax(int v) {
    if (v <= 0) return 100;
    final p = pow(10, (log(v) / ln10).floor()).toInt();
    for (final m in [1, 2, 5, 10]) {
      if (v <= m * p) return m * p;
    }
    return 10 * p;
  }

  void _text(Canvas c, String s, Offset at, Color color, {bool bold = false, TextAlign align = TextAlign.center}) {
    final tp = TextPainter(
      text: TextSpan(
          text: s, style: labelStyle.copyWith(fontSize: 11, color: color, fontWeight: bold ? FontWeight.w600 : null)),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => at.dx - tp.width,
      TextAlign.center => at.dx - tp.width / 2,
      _ => at.dx,
    };
    tp.paint(c, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = TrendChart._left, bottom = TrendChart._bottom, top = TrendChart._top;
    final h = size.height - bottom - top;
    final maxV = _niceMax(groups.fold(0, (m, g) => max(m, max(g.income, g.spent))));
    double y(int v) => top + h * (1 - v / maxV);

    // Recessive grid: three thin lines with short labels.
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      final v = (maxV * f).round();
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), gridPaint);
      _text(canvas, Money.short(v), Offset(left - 6, y(v)), axisText, align: TextAlign.right);
    }

    final gw = (size.width - left) / groups.length;
    final barW = min(18.0, gw * 0.28);
    const gap = 2.0; // surface gap between the pair
    for (final (i, g) in groups.indexed) {
      final cx = left + gw * (i + .5);
      final on = i == selected;
      void bar(double x, int v, Color c) {
        if (v <= 0) return;
        final r = RRect.fromLTRBAndCorners(x, y(v), x + barW, y(0),
            topLeft: const Radius.circular(4), topRight: const Radius.circular(4));
        canvas.drawRRect(r, Paint()..color = on ? c : c.withValues(alpha: .4));
      }

      bar(cx - gap / 2 - barW, g.income, chartIncome);
      bar(cx + gap / 2, g.spent, chartSpent);
      _text(canvas, g.label, Offset(cx, size.height - bottom / 2), on ? strongText : axisText, bold: on);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.groups != groups ||
      old.selected != selected ||
      old.grid != grid ||
      old.axisText != axisText ||
      old.labelStyle != labelStyle;
}

/// A coloured square and a name, for chart legends.
class LegendItem extends StatelessWidget {
  const LegendItem({super.key, required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          // Flexible: a long label wraps instead of overflowing a narrow screen.
          Flexible(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
        ],
      );
}
