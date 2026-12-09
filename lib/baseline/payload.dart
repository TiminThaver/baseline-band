// Baseline personal build, November 30, 2026. Original record times stay intact.
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'build.dart';

/// The tracker backend this build uploads to. Set it at build time with
/// `--dart-define=BASELINE_ORIGIN=https://your-backend.example`; empty means
/// uploads stay off.
const baselineOrigin = baselineStandaloneBuild
    ? ''
    : String.fromEnvironment('BASELINE_ORIGIN');

/// Only actual supported numbers are sent. Recovery and strain are the saved
/// OpenStrap estimates, never WHOOP scores or surrogates. No
/// shifting old records onto today's date. The date-only stamp is explicitly
/// marked so Baseline does not mistake noon UTC for an observation time.
List<Map<String, Object?>> baselineDailySamples(
  Iterable<Map<String, Object?>> rows,
  String sinceDay,
  String today,
) {
  const fields = {
    'resting_hr': ('resting_heart_rate', 'bpm', 20.0, 180.0),
    'hrv': ('hrv_rmssd', 'ms', 0.0, 1000.0),
    'sdnn': ('hrv_sdnn', 'ms', 0.0, 1000.0),
    'resp_rate': ('respiratory_rate', 'breaths/min', 2.0, 80.0),
    'sleep_min': ('sleep_duration', 'minutes', 0.0, 1440.0),
    'readiness': ('recovery_score', 'percent', 0.0, 100.0),
    'strain': ('strain_score', 'score', 0.0, 21.0),
    'skin_temp_z': ('skin_temperature_deviation', 'z-score', -1000.0, 1000.0),
    'stress': ('stress_score', 'score', 0.0, 100.0),
    'steps': ('steps', 'count', 0.0, 200000.0),
    'active_calories': ('active_calories', 'kcal', 0.0, 20000.0),
  };
  return [
    for (final row in rows)
      ...() {
        final day = row['date']?.toString() ?? '';
        if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
            day.compareTo(sinceDay) < 0 ||
            day.compareTo(today) > 0 ||
            row['source'] != 'band') {
          return <Map<String, Object?>>[];
        }
        return [
          for (final entry in fields.entries)
            if (row[entry.key] is num &&
                (row[entry.key] as num).isFinite &&
                (row[entry.key] as num) >= entry.value.$3 &&
                (row[entry.key] as num) <= entry.value.$4)
              <String, Object?>{
                'source_sample_id': 'native:daily:$day:${entry.key}',
                'metric': entry.value.$1,
                'value': row[entry.key],
                'unit': entry.value.$2,
                'sampled_at': '${day}T12:00:00.000Z',
                'metadata': {
                  'granularity': 'daily',
                  'observation_date': day,
                  'time_basis': 'date_only_no_exact_observation_time',
                  'original_source': row['source'],
                  'algorithm_version': row['algo_version'],
                  if (const {
                    'readiness',
                    'strain',
                    'skin_temp_z',
                    'stress',
                    'steps',
                    'active_calories',
                  }.contains(entry.key)) ...{
                    'algorithm': 'openstrap_analytics',
                    'metric_estimate': true,
                    'scale_min': entry.value.$3,
                    'scale_max': entry.value.$4,
                    if (entry.key == 'skin_temp_z') ...{
                      'measurement_context':
                          'relative_overnight_temperature_trend',
                      if (row['skin_baseline_nights'] is num)
                        'baseline_nights': row['skin_baseline_nights'],
                    },
                    if (entry.key == 'stress')
                      'measurement_context': 'overnight_autonomic_estimate',
                  },
                },
              },
        ];
      }(),
  ];
}

List<Map<String, Object?>> baselineHeartSamples(
  Iterable<Map<String, Object?>> minutes,
  DateTime since,
  DateTime now,
) => [
  for (final row in minutes)
    ...() {
      final ts = row['minute_ts'];
      final bpm = row['bpm'];
      if (ts is! num || bpm is! num || !bpm.isFinite || bpm < 20 || bpm > 260) {
        return <Map<String, Object?>>[];
      }
      final at = DateTime.fromMillisecondsSinceEpoch(
        ts.toInt() * 1000,
        isUtc: true,
      );
      if (at.isBefore(since) ||
          !at.add(const Duration(minutes: 1)).isBefore(now)) {
        return <Map<String, Object?>>[];
      }
      return <Map<String, Object?>>[
        {
          'source_sample_id': 'native:hr:${ts.toInt()}',
          'metric': 'heart_rate',
          'value': bpm,
          'unit': 'bpm',
          'sampled_at': at.toIso8601String(),
          'metadata': {
            'granularity': 'minute',
            'aggregation': 'mean',
            'original_source': 'band_history',
            'recorded_seconds': row['seconds'],
          },
        },
      ];
    }(),
];

Map<String, Object?> baselineBatch(
  String deviceId,
  List<Map<String, Object?>> samples,
) {
  final fingerprint = sha256
      .convert(
        utf8.encode(jsonEncode({'device': deviceId, 'samples': samples})),
      )
      .toString();
  return {
    'source': 'openstrap-edge',
    'device_id': deviceId,
    'batch_id': 'native:$fingerprint',
    'samples': samples,
    'records': <Object>[],
    'sync': {
      'status': 'ok',
      'metadata': {'collector': 'Baseline Band', 'transfer': 'automatic'},
    },
  };
}
