import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/daily_readings.dart';
import 'package:openstrap_edge/compute/derivation_engine.dart'
    show kAlgoVersion;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  final now = DateTime(2026, 12, 2, 14);
  final wake = DateTime(2026, 12, 2, 9).millisecondsSinceEpoch;

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''CREATE TABLE v_daily (
      date TEXT, readiness REAL, resting_hr REAL, hrv REAL, sdnn REAL,
      resp_rate REAL, stress REAL, strain REAL, active_calories REAL,
      total_calories REAL, sleep_min REAL, deep_min REAL, rem_min REAL,
      light_min REAL, nap_min REAL, sleep_efficiency REAL, steps REAL,
      worn_min REAL)''');
    await db.execute('''CREATE TABLE metric_series_version (
      date TEXT PRIMARY KEY, algo_version INTEGER, source TEXT)''');
    await db.execute('''CREATE TABLE day_result (
      day_id TEXT, algo_version INTEGER, payload_json TEXT,
      partial INTEGER DEFAULT 0, skipped INTEGER DEFAULT 0,
      PRIMARY KEY(day_id, algo_version))''');
  });
  tearDown(() => db.close());

  Future<void> add({
    String date = '2026-12-02',
    String source = 'band',
    int? version,
    int? resultVersion,
    bool partial = false,
    bool skipped = false,
    int edgeAfterWake = 3600,
    double? recovery = 71,
    double? strain = 8.4,
    Map<String, Object?> extraPayload = const {},
  }) async {
    final v = version ?? kAlgoVersion;
    await db.insert('v_daily', {
      'date': date,
      'readiness': recovery,
      'strain': strain,
      'hrv': 36,
    });
    await db.insert('metric_series_version', {
      'date': date,
      'algo_version': v,
      'source': source,
    });
    await db.insert('day_result', {
      'day_id': date,
      'algo_version': resultVersion ?? v,
      'partial': partial ? 1 : 0,
      'skipped': skipped ? 1 : 0,
      'payload_json': jsonEncode({
        ...extraPayload,
        'sleep': {
          'window': {
            'value': {'offset_ms': wake},
          },
        },
        'data_edge_sec': wake ~/ 1000 + edgeAfterWake,
        'clinical': {
          'readiness_composite': {'note': 'need_baseline:have=2,need=14'},
        },
        'absent_notes': {'strain': 'need_baseline:have=1,need=3'},
        'respiration': {
          'rsa': {'note': 'HF peak unstable across the window — withheld'},
        },
      }),
    });
  }

  Future<List<Map<String, Object?>>> read({int? pin}) => loadBaselineDailyRows(
    executor: db,
    since: '2026-11-30',
    until: '2026-12-02',
    now: now,
    headlinePinLoader: (_) async => pin,
  );

  test(
    'same saved headline is used by all consumers once the night settles',
    () async {
      await add();
      final row = (await read(pin: 74)).single;
      expect(row['readiness'], 74);
      expect(row['strain'], 8.4);
      expect(row['hrv'], 36);
    },
  );

  test('a mid-drain recovery stays absent even when a pin exists', () async {
    await add(edgeAfterWake: 1800);
    final row = (await read(pin: 74)).single;
    expect(row['readiness'], isNull);
    expect(row['strain'], 8.4);
    expect(row['recovery_held'], isTrue);
  });

  test('complete past days are not replaced with today’s pin', () async {
    await add(date: '2026-12-01');
    expect((await read(pin: 99)).single['readiness'], 71);
  });

  test(
    'bounded upload reads retain the newest days after a month of wear',
    () async {
      for (var i = 1; i <= 40; i++) {
        final day = DateTime(2026, 10, i).toIso8601String().substring(0, 10);
        await add(date: day);
      }
      final rows = await loadBaselineDailyRows(
        executor: db,
        since: '2026-10-01',
        until: '2026-12-02',
        now: now,
        headlinePinLoader: (_) async => null,
      );
      expect(rows, hasLength(35));
      expect(rows.first['date'], '2026-11-09');
      expect(rows.last['date'], '2026-10-06');
    },
  );

  test(
    'incomplete, skipped, imported, future and mismatched scores stay absent',
    () async {
      for (final kind in [
        'partial',
        'skipped',
        'import',
        'future',
        'mismatch',
      ]) {
        await db.delete('v_daily');
        await db.delete('metric_series_version');
        await db.delete('day_result');
        await add(
          partial: kind == 'partial',
          skipped: kind == 'skipped',
          source: kind == 'import' ? 'import' : 'band',
          version: kind == 'future' ? kAlgoVersion + 1 : kAlgoVersion,
          resultVersion: kind == 'mismatch' ? kAlgoVersion - 1 : null,
          extraPayload: {
            'scalars': {
              'skin_temp_z': 0.3,
              'stress': 71,
              'steps': 8000,
              'calories': 430,
            },
          },
        );
        final row = (await read(pin: 99)).single;
        expect(row['readiness'], isNull, reason: kind);
        expect(row['strain'], isNull, reason: kind);
        for (final key in [
          'skin_temp_z',
          'stress',
          'steps',
          'active_calories',
        ]) {
          expect(row[key], isNull, reason: '$kind $key');
        }
      }
    },
  );

  test(
    'extra metrics read the exact committed scalars and relative units',
    () async {
      await add(
        extraPayload: {
          'scalars': {
            'skin_temp_z': -0.42,
            'stress': 24.7,
            'steps': 4321,
            'calories': 312,
          },
          'baselines': {
            'skin_temp': {'n_valid': 7},
          },
        },
      );
      final row = (await read()).single;
      expect(row['skin_temp_z'], -0.42);
      expect(row['skin_baseline_nights'], 7);
      expect(row['stress'], 24.7);
      expect(row['steps'], 4321);
      expect(row['active_calories'], 312);
    },
  );

  test(
    'extra metrics withhold incomplete results and never reuse series values',
    () async {
      await add(
        partial: true,
        extraPayload: {
          'scalars': {
            'skin_temp_z': 0.3,
            'stress': 71,
            'steps': 8000,
            'calories': 430,
          },
        },
      );
      await db.update('v_daily', {
        'stress': 88,
        'steps': 15000,
        'active_calories': 800,
      });
      final row = (await read()).single;
      for (final key in ['skin_temp_z', 'stress', 'steps', 'active_calories']) {
        expect(row[key], isNull, reason: key);
      }
    },
  );

  test(
    'skin temperature states the saved baseline count without inventing degrees',
    () async {
      await add(
        extraPayload: {
          'baselines': {
            'skin_temp': {'n_valid': 2},
          },
        },
      );
      final row = (await read()).single;
      expect(row['skin_temp_z'], isNull);
      expect(
        baselineDailyAbsenceSummaries(row)['skin_temperature_deviation'],
        'Baseline 2 / 3 nights',
      );
    },
  );

  test(
    'actual stored absence gates produce concise captions, never zeroes',
    () async {
      await add(recovery: null, strain: null);
      final row = (await read()).single;
      expect(baselineDailyAbsenceSummaries(row), {
        'recovery_score': '12 more nights',
        'strain_score': '2 more days',
        'respiratory_rate': 'Signal too variable',
      });
      expect(baselineDailyAbsenceSummaries({}), isEmpty);
    },
  );
}
