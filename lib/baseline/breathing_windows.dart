import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../compute/derivation_engine.dart' show kAlgoVersion;
import '../data/day_label.dart';
import '../data/db.dart';
import '../data/series_codec.dart';

class BaselineBreathingWindow {
  const BaselineBreathingWindow(this.epochSeconds, this.breathsPerMinute);
  final int epochSeconds;
  final double breathsPerMinute;
}

/// Accepted short-window RSA estimates already saved by the original engine.
/// They are never substituted for the independently qualified overnight rate.
/// Extract only this small curve, using the exact committed daily provenance.
Future<List<BaselineBreathingWindow>> loadBaselineBreathingWindows(
  String date, {
  DatabaseExecutor? executor,
}) async {
  final start = localDayStartSec(date);
  final end = localDayEndSec(date);
  if (start == null || end == null) return const [];
  Future<List<BaselineBreathingWindow>> read(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      '''
      SELECT json_extract(r.payload_json, '\$.series.resp_day') AS curve
      FROM metric_series_version v
      JOIN day_result r ON r.day_id = v.date AND r.algo_version = v.algo_version
      WHERE v.date = ? AND v.source = 'band' AND r.algo_version <= ?
        AND r.partial = 0 AND r.skipped = 0 LIMIT 1
    ''',
      [date, kAlgoVersion],
    );
    final curve = rows.isEmpty ? null : rows.single['curve'];
    return baselineBreathingWindowsFromCurve(
      curve,
      start: start,
      end: end,
    ).reversed.take(6).toList(growable: false);
  }

  return executor == null ? LocalDb.withReadExecutor(read) : read(executor);
}

/// Shared decoder for saved accepted curves, before any display truncation.
List<BaselineBreathingWindow> baselineBreathingWindowsFromCurve(
  Object? curve, {
  required int start,
  required int end,
}) {
  if (curve is! String) return const [];
  final decoded = SeriesCodec.decodeCurve(jsonDecode(curve));
  if (decoded is! List) return const [];
  final byTime = <int, BaselineBreathingWindow>{};
  for (final point in decoded) {
    if (point is! Map) continue;
    final t = point['t'];
    final v = point['v'];
    if (t is! num ||
        !t.isFinite ||
        t != t.roundToDouble() ||
        t < start ||
        t >= end ||
        v is! num ||
        !v.isFinite ||
        v < 6 ||
        v > 30) {
      continue;
    }
    byTime[t.toInt()] = BaselineBreathingWindow(t.toInt(), v.toDouble());
  }
  final accepted = byTime.values.toList()
    ..sort((a, b) => a.epochSeconds.compareTo(b.epochSeconds));
  return accepted;
}
