import 'package:sqflite/sqflite.dart';

import '../compute/derivation_engine.dart' show kAlgoVersion;
import '../data/db.dart';
import '../models/metric.dart' show whyFromNote;
import 'metric_history.dart';

/// The saved estimator's explanation for this exact day's breathing result.
///
/// Read alongside the existing daily projection, never as a numeric fallback.
/// Its version/source stamp must match the series being displayed. An absent
/// date has no fallback to another night; incomplete results cannot explain an
/// older committed series. SQL extracts only the small note, without decoding
/// the bundle's curves on the UI isolate. Read failures propagate to retry UI.
Future<String?> loadBaselineBreathingNote(
  String date, {
  DatabaseExecutor? executor,
}) =>
    loadBaselineMetricNote(BaselineMetric.breathing, date, executor: executor);

Future<String?> loadBaselineMetricNote(
  BaselineMetric metric,
  String date, {
  DatabaseExecutor? executor,
}) async {
  final path = switch (metric) {
    BaselineMetric.breathing => '\$.respiration.rsa.note',
    BaselineMetric.recovery => '\$.clinical.readiness_composite.note',
    BaselineMetric.strain => '\$.absent_notes.strain',
    BaselineMetric.skinTemperature => '\$.wellness.skin_temp.note',
    BaselineMetric.stress => '\$.stress.note',
    _ => null,
  };
  if (path == null) return null;
  Future<String?> read(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      '''SELECT json_extract(r.payload_json, ?) AS note,
      json_extract(r.payload_json, '\$.baselines.skin_temp.n_valid') AS skin_nights
      FROM metric_series_version v
      JOIN day_result r ON r.day_id = v.date AND r.algo_version = v.algo_version
      WHERE v.date = ? AND v.source = 'band' AND r.algo_version <= ?
        AND r.partial = 0 AND r.skipped = 0
      LIMIT 1''',
      [path, date, kAlgoVersion],
    );
    if (metric == BaselineMetric.skinTemperature && rows.isNotEmpty) {
      final nights = rows.single['skin_nights'];
      if (nights is num && nights < 3) {
        return 'Personal baseline: ${nights.toInt()} usable nights saved; at least 3 prior nights are needed. A qualified overnight signal is also required. The relative sensor channel cannot provide a calibrated temperature in °C.';
      }
      return 'The saved overnight analysis did not qualify a skin-temperature deviation for this day. A usable signal and a sufficiently varied personal baseline are required; no temperature is inferred.';
    }
    final note = rows.isEmpty ? null : rows.single['note'];
    return note is String
        ? whyFromNote(
            note,
            unit: metric == BaselineMetric.strain ? 'days' : 'nights',
          )
        : null;
  }

  return executor == null ? LocalDb.withReadExecutor(read) : read(executor);
}
