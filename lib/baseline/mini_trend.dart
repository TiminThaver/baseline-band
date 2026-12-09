import 'package:flutter/material.dart';
import '../ui2/theme.dart';

/// A small projection of observed values, never an illustrative waveform.
/// Null positions are kept as gaps, including for an unavailable current day.
class BaselineMiniTrend extends StatelessWidget {
  const BaselineMiniTrend({
    super.key,
    required this.values,
    this.dotted = true,
    this.label = 'Saved daily readings',
  });
  final List<double?> values;
  final bool dotted;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label. ${values.whereType<double>().length} recorded points.',
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _ObservedTrendPainter(values, dotted),
        size: const Size(double.infinity, 30),
      ),
    ),
  );
}

class _ObservedTrendPainter extends CustomPainter {
  _ObservedTrendPainter(this.values, this.dotted);
  final List<double?> values;
  final bool dotted;

  @override
  void paint(Canvas canvas, Size size) {
    final observed = values
        .whereType<double>()
        .where((v) => v.isFinite)
        .toList();
    if (observed.isEmpty || size.isEmpty) return;
    final low = observed.reduce((a, b) => a < b ? a : b);
    final high = observed.reduce((a, b) => a > b ? a : b);
    final span = high - low;
    final first = values.indexWhere((v) => v != null && v.isFinite);
    final last = values.lastIndexWhere((v) => v != null && v.isFinite);
    final ink = Paint()
      ..color = B.secondary.withValues(alpha: .65)
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    Offset? previous;
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null || !value.isFinite) {
        previous = null;
        continue;
      }
      final point = Offset(
        last == first
            ? size.width / 2
            : 4 + (i - first) * (size.width - 8) / (last - first),
        span == 0
            ? size.height / 2
            : size.height - 5 - (value - low) / span * (size.height - 10),
      );
      if (!dotted && previous != null) {
        canvas.drawLine(previous, point, ink..color = B.blue);
      }
      canvas.drawCircle(
        point,
        i == last ? 3 : 1.8,
        ink..color = i == last ? B.blue : B.secondary.withValues(alpha: .65),
      );
      previous = point;
    }
  }

  @override
  bool shouldRepaint(covariant _ObservedTrendPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.dotted != dotted;
}
