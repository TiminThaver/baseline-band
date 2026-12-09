// Baseline personal build. Display only: adds up already saved sleep periods.
// It never detects, restages or uploads sleep; each day's own value is unchanged.
import 'dart:convert';
import 'package:sqflite/sqflite.dart';

import '../compute/derivation_engine.dart' show kAlgoVersion;
import '../data/day_label.dart';

class BaselineSleepBlock {
  const BaselineSleepBlock({
    required this.start,
    required this.end,
    required this.minutes,
  });
  final DateTime start, end;

  /// Estimated time asleep, not time in bed.
  final int minutes;
}

int combinedSleepMinutes(List<BaselineSleepBlock> blocks) =>
    blocks.fold(0, (sum, block) => sum + block.minutes);

/// Every saved sleep that started within 24 hours of [today]'s last wake.
///
/// Sleep is filed under the day it ended, so an afternoon block and the next
/// morning's block land on different days. Two ordinary nights start more than
/// 24 hours before the later wake, so one never joins the other. With no sleep
/// ending today, or an unmeasured block, nothing is combined.
List<BaselineSleepBlock> combineSleepBlocks(
  Map<String, Object?> periodsByDay,
  String today,
) {
  final current = _periods(periodsByDay[today]);
  if (current.isEmpty) return const [];
  final lastWake = current.map((p) => p.off).reduce((a, b) => a > b ? a : b);
  final recent =
      [
          ...current,
          ..._periods(periodsByDay[dayLabelBefore(today, 1)]),
        ].where((p) => p.on > lastWake - Duration.secondsPerDay).toList()
        ..sort((a, b) => (b.off - b.on).compareTo(a.off - a.on));
  final kept = <({int on, int off, int? minutes})>[];
  for (final p in recent) {
    if (kept.any((k) => p.on < k.off && k.on < p.off)) continue;
    if (p.minutes == null) return const [];
    kept.add(p);
  }
  kept.sort((a, b) => a.on.compareTo(b.on));
  return [
    for (final p in kept)
      BaselineSleepBlock(
        start: DateTime.fromMillisecondsSinceEpoch(p.on * 1000),
        end: DateTime.fromMillisecondsSinceEpoch(p.off * 1000),
        minutes: p.minutes!,
      ),
  ];
}

List<({int on, int off, int? minutes})> _periods(Object? stored) {
  if (stored is! String) return const [];
  try {
    final decoded = jsonDecode(stored);
    final raw = decoded is Map ? decoded['periods'] : null;
    if (raw is! List) return const [];
    return [
      for (final p in raw.whereType<Map>())
        if ((p['onset_ts'], p['wake_ts']) case (
          final num on,
          final num off,
        ) when off > on)
          (
            on: on.toInt(),
            off: off.toInt(),
            minutes: switch (p['duration_min']) {
              final num m when m >= 0 && m <= 1440 => m.toInt(),
              _ => null,
            },
          ),
    ];
  } on FormatException {
    return const [];
  }
}

/// Reads only the saved periods that back the numbers already on screen: same
/// band source and algorithm version as the daily values, nothing before
/// [firstDay].
Future<List<BaselineSleepBlock>> loadBaselineSleepBlocks(
  String today, {
  required String firstDay,
  required DatabaseExecutor executor,
}) async {
  final rows = await executor.rawQuery(
    '''SELECT v.date AS date, json_extract(r.payload_json, '\$.sleep_periods') AS periods
    FROM metric_series_version v
    JOIN day_result r ON r.day_id = v.date AND r.algo_version = v.algo_version
    WHERE v.date IN (?, ?) AND v.date >= ? AND v.source = 'band'
      AND r.algo_version <= ? AND r.partial = 0 AND r.skipped = 0''',
    [today, dayLabelBefore(today, 1), firstDay, kAlgoVersion],
  );
  return combineSleepBlocks({
    for (final row in rows) row['date'] as String: row['periods'],
  }, today);
}
