import 'package:openstrap_analytics/onehz.dart' as ana;
import 'package:sqflite/sqflite.dart';

import '../compute/derivation_engine.dart' show kAlgoVersion;
import '../data/day_label.dart';
import '../data/db.dart';
import 'breathing_windows.dart';

class BaselineSleepBreathingEstimate {
  const BaselineSleepBreathingEstimate({
    required this.date,
    required this.medianBrpm,
    required this.sampleCount,
    required this.firstWindowEndSec,
    required this.lastWindowEndSec,
    required this.windows,
  });
  final String date;
  final double medianBrpm;
  final int sampleCount, firstWindowEndSec, lastWindowEndSec;
  final List<BaselineBreathingWindow> windows;
}

/// A separately labelled descriptive summary, never the canonical night rate.
/// The selected main sleep owns membership. Read all accepted estimates from
/// its calendar day and prior day, before taking any six-point display slice.
Future<BaselineSleepBreathingEstimate?> loadBaselineSleepBreathingEstimate(
  String date, {
  required DateTime trackingStart,
  DatabaseExecutor? executor,
}) async {
  final firstWear = dayLabelOf(trackingStart);
  final firstWearSec = localDayStartSec(firstWear);
  final previous = dayLabelBefore(date, 1);
  if (firstWearSec == null ||
      previous == null ||
      date.compareTo(firstWear) < 0) {
    return null;
  }
  Future<BaselineSleepBreathingEstimate?> read(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      '''
      SELECT r.day_id AS date,
        json_extract(r.payload_json, '\$.sleep.window.value.onset_ms') AS onset_ms,
        json_extract(r.payload_json, '\$.sleep.window.value.offset_ms') AS offset_ms,
        json_extract(r.payload_json, '\$.series.resp_day') AS curve
      FROM metric_series_version v
      JOIN day_result r ON r.day_id = v.date AND r.algo_version = v.algo_version
      WHERE v.date IN (?, ?) AND v.date >= ? AND v.source = 'band'
        AND r.algo_version <= ? AND r.partial = 0 AND r.skipped = 0
      ORDER BY v.date ASC LIMIT 2
    ''',
      [previous, date, firstWear, kAlgoVersion],
    );
    final selected = rows.where((r) => r['date'] == date);
    if (selected.isEmpty) return null;
    final onset = selected.single['onset_ms'];
    final offset = selected.single['offset_ms'];
    if (onset is! num ||
        offset is! num ||
        !onset.isFinite ||
        !offset.isFinite) {
      return null;
    }
    final onsetSec = onset.toInt() ~/ 1000;
    final offsetSec = offset.toInt() ~/ 1000;
    if (dayLabelOf(DateTime.fromMillisecondsSinceEpoch(offsetSec * 1000)) !=
        date) {
      return null;
    }
    final points = <BaselineBreathingWindow>[];
    for (final row in rows) {
      final curveDay = row['date'] as String;
      final start = localDayStartSec(curveDay);
      final end = localDayEndSec(curveDay);
      if (start == null || end == null) continue;
      points.addAll(
        baselineBreathingWindowsFromCurve(
          row['curve'],
          start: start,
          end: end,
        ).where((p) => p.epochSeconds >= firstWearSec + 600),
      );
    }
    final summary = ana.summarizeSleepRespiratoryWindows(
      [
        for (final p in points)
          (epochSeconds: p.epochSeconds, breathsPerMinute: p.breathsPerMinute),
      ],
      sleepOnsetSec: onsetSec,
      sleepOffsetSec: offsetSec,
    );
    if (summary == null) return null;
    final supporting =
        points
            .where(
              (p) =>
                  p.epochSeconds >= onsetSec + 600 &&
                  p.epochSeconds <= offsetSec,
            )
            .toList()
          ..sort((a, b) => b.epochSeconds.compareTo(a.epochSeconds));
    return BaselineSleepBreathingEstimate(
      date: date,
      medianBrpm: summary.medianBrpm,
      sampleCount: summary.sampleCount,
      firstWindowEndSec: summary.firstWindowEndSec,
      lastWindowEndSec: summary.lastWindowEndSec,
      windows: List.unmodifiable(supporting.take(6)),
    );
  }

  return executor == null ? LocalDb.withReadExecutor(read) : read(executor);
}
