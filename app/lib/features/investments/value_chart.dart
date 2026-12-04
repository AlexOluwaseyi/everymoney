import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/investments.dart';
import '../analysis/trend_chart.dart' show LegendItem;

/// Line colours, checked with the data-viz palette validator: the value line
/// stays apart from the grey for colour-blind readers in both themes. The
/// grey is deliberately colourless: "put in" is a reference line, and it is
/// dashed too, so it never relies on colour alone.
const _valueLight = Color(0xFF7C3AED);
const _valueDark = Color(0xFF8B5CF6);
const _putInGrey = Color(0xFF8A8F98);

/// How an investment's value moved against what you put in. Tap the chart to
/// read any change; the latest is shown at first.
class ValueChart extends StatefulWidget {
  const ValueChart({super.key, required this.points, this.now});
  final List<ValuePoint> points;

  /// Where the lines end on the right. Defaults to the current time.
  final DateTime? now;

  @override
  State<ValueChart> createState() => _ValueChartState();
}

class _ValueChartState extends State<ValueChart> {
  int? _selected;

  static const double _height = 160, _left = 52, _right = 8;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final pts = widget.points;
    final sel = (_selected ?? pts.length - 1).clamp(0, pts.length - 1);
    final p = pts[sel];
    final valueColor = t.brightness == Brightness.dark ? _valueDark : _valueLight;
    final end = _end(pts, widget.now);
    final gainColor = p.gain == 0 ? null : (p.gain > 0 ? context.money.income : context.money.expense);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            LegendItem(color: valueColor, label: 'Worth'),
            const LegendItem(color: _putInGrey, label: 'Net put in (dashed)'),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          label:
              'Value over time. Started at ${Money.format(pts.first.value)} on ${fmtDate(pts.first.at)}; '
              'now worth ${Money.format(pts.last.value)} after putting in ${Money.format(pts.last.putIn)}.',
          child: SizedBox(
            height: _height,
            child: LayoutBuilder(
              builder: (context, box) {
                double xOf(DateTime d) => _x(d, pts.first.at, end, box.maxWidth);
                return GestureDetector(
                  // The nearest change to the finger, so any spot works.
                  onTapUp: (d) {
                    var best = 0;
                    for (var i = 1; i < pts.length; i++) {
                      if ((xOf(pts[i].at) - d.localPosition.dx).abs() <
                          (xOf(pts[best].at) - d.localPosition.dx).abs()) {
                        best = i;
                      }
                    }
                    setState(() => _selected = best);
                  },
                  child: CustomPaint(
                    size: Size(box.maxWidth, _height),
                    painter: _ValuePainter(
                      points: pts,
                      end: end,
                      selected: sel,
                      valueColor: valueColor,
                      grid: t.colorScheme.outlineVariant,
                      axisText: t.colorScheme.onSurfaceVariant,
                      surface: t.colorScheme.surfaceContainerLow,
                      labelStyle: t.textTheme.labelSmall ?? const TextStyle(fontSize: 11),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 6),
        // The readout for the tapped point, in text colours, not series colours.
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${fmtDate(p.at)}: ', style: t.textTheme.bodySmall),
              TextSpan(
                text: 'worth ${Money.format(p.value)}',
                style: t.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              TextSpan(text: ', net put in ${Money.format(p.putIn)}, ', style: t.textTheme.bodySmall),
              TextSpan(
                text: '${p.gain >= 0 ? 'gain' : 'loss'} ${Money.format(p.gain, signed: true)}',
                style: t.textTheme.bodySmall?.copyWith(color: gainColor),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static DateTime _end(List<ValuePoint> pts, DateTime? now) {
    final n = now ?? DateTime.now();
    final last = pts.last.at;
    // A little room after the last change, so its step is visible.
    return n.isAfter(last) ? n : last.add(const Duration(days: 1));
  }

  static double _x(DateTime d, DateTime start, DateTime end, double width) {
    final span = max(1, end.difference(start).inSeconds);
    return _left + (width - _left - _right) * d.difference(start).inSeconds / span;
  }
}

class _ValuePainter extends CustomPainter {
  _ValuePainter({
    required this.points,
    required this.end,
    required this.selected,
    required this.valueColor,
    required this.grid,
    required this.axisText,
    required this.surface,
    required this.labelStyle,
  });

  final List<ValuePoint> points;
  final DateTime end;
  final int selected;
  final Color valueColor, grid, axisText, surface;
  final TextStyle labelStyle;

  static const double _bottom = 20, _top = 8;

  void _text(Canvas c, String s, Offset at, {TextAlign align = TextAlign.center}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: labelStyle.copyWith(fontSize: 11, color: axisText),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => at.dx - tp.width,
      TextAlign.left => at.dx,
      _ => at.dx - tp.width / 2,
    };
    tp.paint(c, Offset(dx, at.dy - tp.height / 2));
  }

  /// Rounds up to a whole number of the leading digit's unit (671k → 700k),
  /// so the gridline labels are round figures.
  static int _roundUp(int v) {
    if (v <= 0) return 100;
    final unit = pow(10, (log(v) / ln10).floor()).toInt();
    final steps = (v / unit).ceil();
    // Keep the midpoint a round figure too (an odd 7 → 8, halfway 4).
    return (steps.isOdd && steps > 1 ? steps + 1 : steps) * unit;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final start = points.first.at;
    double x(DateTime d) => _ValueChartState._x(d, start, end, size.width);

    // The scale covers both lines with some headroom; it starts at zero so a
    // small wobble doesn't look like a crash.
    final top = points.fold(0, (m, p) => max(m, max(p.value, p.putIn)));
    final maxV = _roundUp(top);
    final h = size.height - _bottom - _top;
    double y(int v) => _top + h * (1 - v.clamp(0, maxV) / maxV);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      final v = (maxV * f).round();
      canvas.drawLine(Offset(_ValueChartState._left, y(v)), Offset(size.width, y(v)), gridPaint);
      _text(canvas, Money.short(v), Offset(_ValueChartState._left - 6, y(v)), align: TextAlign.right);
    }
    _text(canvas, fmtDate(start), Offset(_ValueChartState._left, size.height - _bottom / 2), align: TextAlign.left);
    _text(
      canvas,
      fmtDate(end),
      Offset(size.width - _ValueChartState._right, size.height - _bottom / 2),
      align: TextAlign.right,
    );

    // A step line: flat until the next change, then straight up or down.
    Path steps(int Function(ValuePoint) v) {
      final path = Path()..moveTo(x(points.first.at), y(v(points.first)));
      for (var i = 1; i < points.length; i++) {
        path.lineTo(x(points[i].at), y(v(points[i - 1])));
        path.lineTo(x(points[i].at), y(v(points[i])));
      }
      path.lineTo(x(end), y(v(points.last)));
      return path;
    }

    final putIn = Paint()
      ..color = _putInGrey
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final metric in steps((p) => p.putIn).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, min(d + 5, metric.length)), putIn);
      }
    }
    canvas.drawPath(
      steps((p) => p.value),
      Paint()
        ..color = valueColor
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );

    // The selected point: a marker with a ring of the card's colour.
    final s = points[selected];
    final at = Offset(x(s.at), y(s.value));
    canvas.drawLine(Offset(at.dx, _top), Offset(at.dx, size.height - _bottom), gridPaint);
    canvas.drawCircle(at, 6, Paint()..color = surface);
    canvas.drawCircle(at, 4.5, Paint()..color = valueColor);
  }

  @override
  bool shouldRepaint(_ValuePainter old) =>
      old.points != points ||
      old.selected != selected ||
      old.end != end ||
      old.valueColor != valueColor ||
      old.grid != grid ||
      old.labelStyle != labelStyle;
}
