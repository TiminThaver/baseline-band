import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/payload.dart';

void main() {
  test(
    'a descriptive sleep summary is never uploaded as canonical respiration',
    () {
      expect(
        baselineDailySamples(
          [
            {
              'date': '2026-12-02',
              'source': 'band',
              'resp_rate': null,
              'sleep_window_median': 19.3,
              'sleep_window_count': 31,
            },
          ],
          '2026-11-30',
          '2026-12-02',
        ),
        isEmpty,
      );
    },
  );
  test(
    'extra metrics preserve signed relative temperature and honest estimates',
    () {
      final samples = baselineDailySamples(
        [
          {
            'date': '2026-12-02',
            'source': 'band',
            'algo_version': 143,
            'skin_temp_z': -0.42,
            'skin_baseline_nights': 7,
            'stress': 24.7,
            'steps': 4321,
            'active_calories': 312,
          },
          {
            'date': '2026-12-02',
            'source': 'import',
            'skin_temp_z': 32.4,
            'steps': 123,
          },
          {
            'date': '2026-12-02',
            'source': 'band',
            'stress': 101,
            'steps': -1,
            'active_calories': double.nan,
            'skin_temp_z': double.infinity,
          },
        ],
        '2026-11-30',
        '2026-12-02',
      );
      expect(samples.map((s) => s['metric']), [
        'skin_temperature_deviation',
        'stress_score',
        'steps',
        'active_calories',
      ]);
      expect(samples.map((s) => s['unit']), [
        'z-score',
        'score',
        'count',
        'kcal',
      ]);
      expect(samples.first['value'], -0.42);
      expect((samples.first['metadata'] as Map)['baseline_nights'], 7);
      expect(
        samples.every((s) => (s['metadata'] as Map)['metric_estimate'] == true),
        isTrue,
      );
      expect(samples.any((s) => s['unit'] == 'celsius'), isFalse);
    },
  );
  test('saved OpenStrap estimates keep their scales and provenance', () {
    final samples = baselineDailySamples(
      [
        {
          'date': '2026-12-02',
          'source': 'band',
          'readiness': 73,
          'strain': 8.4,
          'algo_version': 142,
        },
        {
          'date': '2026-12-02',
          'source': 'band',
          'readiness': null,
          'strain': null,
        },
        {
          'date': '2026-12-02',
          'source': 'band',
          'readiness': 101,
          'strain': 21.1,
        },
        {
          'date': '2026-12-02',
          'source': 'import',
          'readiness': 99,
          'strain': 19,
        },
      ],
      '2026-11-30',
      '2026-12-02',
    );
    expect(samples.map((s) => s['metric']), ['recovery_score', 'strain_score']);
    expect(samples.first['unit'], 'percent');
    expect(samples.last['unit'], 'score');
    expect(samples.last['value'], 8.4);
    expect((samples.last['metadata'] as Map)['scale_max'], 21);
    expect((samples.first['metadata'] as Map)['metric_estimate'], true);
    expect(
      (samples.first['metadata'] as Map)['algorithm'],
      'openstrap_analytics',
    );
  });
  test(
    'old band history, unknown provenance, absent metrics and future days stay out',
    () {
      final samples = baselineDailySamples(
        [
          {'date': '2026-11-17', 'source': 'band', 'hrv': 50},
          {'date': '2026-11-20', 'source': 'band', 'resting_hr': 55},
          {'date': '2026-12-01', 'source': 'band', 'hrv': 50},
          {'date': '2026-11-30', 'source': 'unknown', 'hrv': 50},
          {
            'date': '2026-11-30',
            'source': 'band',
            'resting_hr': null,
            'hrv': 44,
            'sleep_min': null,
          },
        ],
        '2026-11-30',
        '2026-11-30',
      );
      expect(samples, hasLength(1));
      expect(samples.single['metric'], 'hrv_rmssd');
      expect(samples.single['sampled_at'], '2026-11-30T12:00:00.000Z');
      expect(
        (samples.single['metadata'] as Map)['observation_date'],
        '2026-11-30',
      );
    },
  );
  test(
    'heart-rate timestamps never become the upload time; incomplete minutes are held back',
    () {
      final now = DateTime.utc(2026, 11, 30, 17, 2);
      int stamp(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;
      final samples = baselineHeartSamples(
        [
          {'minute_ts': stamp(DateTime.utc(2026, 11, 20)), 'bpm': 60},
          {
            'minute_ts': stamp(DateTime.utc(2026, 11, 30, 17)),
            'bpm': 63,
            'seconds': 40,
          },
          {'minute_ts': stamp(now), 'bpm': 70},
          {
            'minute_ts': stamp(now.subtract(const Duration(minutes: 10))),
            'bpm': 0,
          },
        ],
        DateTime.utc(2026, 11, 30),
        now,
      );
      expect(samples, hasLength(1));
      expect(samples.single['sampled_at'], '2026-11-30T17:00:00.000Z');
      expect(samples.single['value'], 63);
      final a = baselineBatch('baseline-iphone-example', samples);
      expect(a, baselineBatch('baseline-iphone-example', samples));
      expect(
        a['batch_id'],
        isNot(baselineBatch('baseline-iphone-other', samples)['batch_id']),
      );
      expect(
        a['batch_id'],
        isNot(
          baselineBatch('baseline-iphone-example', [
            {...samples.single, 'value': 64},
          ])['batch_id'],
        ),
      );
    },
  );
}
