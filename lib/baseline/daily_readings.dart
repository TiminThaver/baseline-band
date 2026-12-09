import 'package:sqflite/sqflite.dart';

import '../compute/derivation_engine.dart' show kAlgoVersion, overnightSettled;
import '../data/csv_export.dart';
import '../data/day_label.dart';
import '../data/db.dart';
import '../models/metric.dart' show needMoreNightsFromNote;

/// Saved band values shared by the companion's overview, history and uploader.
/// Small JSON extracts keep full curves off the UI isolate. The newly exposed
/// scores require a matching complete result; today's recovery also observes
/// the existing settled-night policy and frozen morning headline.
Future<List<Map<String, Object?>>> loadBaselineDailyRows({
  required DatabaseExecutor executor,
  required String since,
  required String until,
  DateTime? now,
  Future<int?> Function(String day)? headlinePinLoader,
}) async {
  final at = now ?? DateTime.now();
  final today = todayLabel(at);
  final sql = kCsvExportSets.firstWhere((s) => s.name == 'daily').sql;
  final rows = await executor.rawQuery(
    '''
    SELECT d.*, r.partial AS score_partial, r.skipped AS score_skipped,
      r.algo_version AS score_version,
      json_extract(r.payload_json, '\$.sleep.window.value.offset_ms') AS wake_ms,
      json_extract(r.payload_json, '\$.data_edge_sec') AS data_edge_sec,
      json_extract(r.payload_json, '\$.respiration.rsa.note') AS breathing_note,
      json_extract(r.payload_json, '\$.clinical.readiness_composite.note') AS recovery_note,
      json_extract(r.payload_json, '\$.absent_notes.strain') AS strain_note,
      json_extract(r.payload_json, '\$.scalars.skin_temp_z') AS skin_temp_z,
      json_extract(r.payload_json, '\$.baselines.skin_temp.n_valid') AS skin_baseline_nights,
      json_extract(r.payload_json, '\$.wellness.skin_temp.note') AS skin_note,
      json_extract(r.payload_json, '\$.scalars.stress') AS saved_stress,
      json_extract(r.payload_json, '\$.scalars.steps') AS saved_steps,
      json_extract(r.payload_json, '\$.scalars.calories') AS saved_active_calories
    FROM ($sql) d
    LEFT JOIN day_result r ON r.day_id = d.date
      AND r.algo_version = d.algo_version AND r.algo_version <= ?
    WHERE d.date >= ? AND d.date <= ? ORDER BY d.date DESC LIMIT 35
  ''',
    [kAlgoVersion, since, until],
  );
  final pin = rows.any((r) => r['date'] == today)
      ? await (headlinePinLoader ?? LocalDb.headlinePinFor)(today)
      : null;
  return [
    for (final row in rows)
      () {
        final result = Map<String, Object?>.from(row);
        final valid =
            row['source'] == 'band' &&
            row['score_version'] != null &&
            row['score_partial'] == 0 &&
            row['score_skipped'] == 0;
        result['score_reason_valid'] = valid;
        // Same committed result as the daily stamp; never a stale series value
        // or another source's score. These are read projections, not estimates
        // computed on the UI isolate.
        result['skin_temp_z'] = valid ? row['skin_temp_z'] : null;
        result['stress'] = valid ? row['saved_stress'] : null;
        result['steps'] = valid ? row['saved_steps'] : null;
        result['active_calories'] = valid ? row['saved_active_calories'] : null;
        if (!valid) {
          result['readiness'] = null;
          result['strain'] = null;
        } else if (row['date'] == today) {
          final wake = row['wake_ms'];
          final edge = row['data_edge_sec'];
          final settled =
              edge is num &&
              overnightSettled(
                sleepOffsetSec: wake is num ? wake.toInt() ~/ 1000 : null,
                dataEdgeSec: edge.toInt(),
                nowSec: at.millisecondsSinceEpoch ~/ 1000,
              );
          if (!settled) {
            result['readiness'] = null;
            result['recovery_held'] = true;
          } else if (pin != null) {
            result['readiness'] = pin;
          }
        }
        return result;
      }(),
  ];
}

/// Concise captions only from this day's saved gate, never a guessed diagnosis.
Map<String, String> baselineDailyAbsenceSummaries(Map<String, Object?> row) {
  if (row['score_reason_valid'] != true) return {};
  final result = <String, String>{};
  for (final spec in [
    ('readiness', 'recovery_score', 'recovery_note', 'nights'),
    ('strain', 'strain_score', 'strain_note', 'days'),
  ]) {
    if (row[spec.$1] is num) continue;
    final note = row[spec.$3];
    final remaining = needMoreNightsFromNote(note is String ? note : null);
    if (remaining != null) {
      final unit = remaining == 1
          ? spec.$4.substring(0, spec.$4.length - 1)
          : spec.$4;
      result[spec.$2] = '$remaining more $unit';
    }
  }
  if (row['readiness'] == null &&
      row['recovery_held'] == true &&
      !result.containsKey('recovery_score')) {
    result['recovery_score'] = 'Night still settling';
  }
  final breathingNote = row['breathing_note'];
  if (row['resp_rate'] == null &&
      breathingNote is String &&
      breathingNote.startsWith('HF peak unstable across')) {
    result['respiratory_rate'] = 'Signal too variable';
  }
  if (row['skin_temp_z'] == null && row['skin_baseline_nights'] is num) {
    final nights = row['skin_baseline_nights'];
    result['skin_temperature_deviation'] = nights is num && nights < 3
        ? 'Baseline ${nights.toInt()} / 3 nights'
        : 'Signal not qualified';
  }
  return result;
}
