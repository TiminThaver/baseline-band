import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/sleep_breathing_summary.dart';
import 'package:openstrap_edge/compute/derivation_engine.dart'
    show kAlgoVersion;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  final onset = DateTime(2026, 12, 1, 23, 30).millisecondsSinceEpoch ~/ 1000;
  final midnight = DateTime(2026, 12, 2).millisecondsSinceEpoch ~/ 1000;
  final wake = DateTime(2026, 12, 2, 2, 30).millisecondsSinceEpoch ~/ 1000;
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute(
      'CREATE TABLE metric_series_version (date TEXT PRIMARY KEY, algo_version INTEGER, source TEXT)',
    );
    await db.execute(
      'CREATE TABLE day_result (day_id TEXT, algo_version INTEGER, payload_json TEXT, partial INTEGER DEFAULT 0, skipped INTEGER DEFAULT 0)',
    );
    for (final date in ['2026-12-01', '2026-12-02']) {
      await db.insert('metric_series_version', {
        'date': date,
        'algo_version': kAlgoVersion,
        'source': 'band',
      });
      final points = date == '2026-12-01'
          ? [
              for (var i = 0; i < 4; i++) {'t': onset + 600 + i * 300, 'v': 10},
              {'t': onset + 60, 'v': 29},
            ]
          : [
              for (var i = 0; i < 12; i++)
                {'t': midnight + i * 300, 'v': i < 6 ? 10 : 25},
              {'t': midnight + 12 * 3600, 'v': 29},
            ];
      await db.insert('day_result', {
        'day_id': date,
        'algo_version': kAlgoVersion,
        'payload_json': jsonEncode({
          'sleep': {
            'window': {
              'value': {'onset_ms': onset * 1000, 'offset_ms': wake * 1000},
            },
          },
          'series': {'resp_day': points},
        }),
      });
    }
  });
  tearDown(() => db.close());
  Future<BaselineSleepBreathingEstimate?> read({DateTime? firstWear}) =>
      loadBaselineSleepBreathingEstimate(
        '2026-12-02',
        trackingStart: firstWear ?? DateTime(2026, 11, 30),
        executor: db,
      );

  test(
    'cross-midnight median uses all accepted sleep estimates before display truncation',
    () async {
      final estimate = (await read())!;
      expect(estimate.sampleCount, 16);
      expect(
        estimate.medianBrpm,
        10,
      ); // Latest six alone would misleadingly be 25.
      expect(estimate.firstWindowEndSec, onset + 600);
      expect(estimate.lastWindowEndSec, midnight + 3300);
      expect(estimate.windows, hasLength(6));
      expect(estimate.windows.every((p) => p.breathsPerMinute == 25), isTrue);
    },
  );

  test(
    'first-wear cutoff excludes prior ownership and windows straddling it',
    () async {
      final estimate = (await read(firstWear: DateTime(2026, 12, 2)))!;
      expect(estimate.sampleCount, 10);
      expect(estimate.firstWindowEndSec, midnight + 600);
      expect(await read(firstWear: DateTime(2026, 12, 3)), isNull);
    },
  );

  test(
    'imports and incomplete previous curves cannot contribute to the selected night',
    () async {
      await db.update(
        'metric_series_version',
        {'source': 'import'},
        where: 'date = ?',
        whereArgs: ['2026-12-01'],
      );
      expect((await read())!.sampleCount, 12);
      await db.update('metric_series_version', {'source': 'band'});
      await db.update(
        'day_result',
        {'partial': 1},
        where: 'day_id = ?',
        whereArgs: ['2026-12-01'],
      );
      expect((await read())!.sampleCount, 12);
    },
  );

  test(
    'missing, skipped, mismatched or future selected-night results never borrow another night',
    () async {
      for (final kind in [
        'skipped',
        'partial',
        'mismatch',
        'future',
        'import',
      ]) {
        await db.update('day_result', {
          'partial': 0,
          'skipped': 0,
          'algo_version': kAlgoVersion,
        });
        await db.update('metric_series_version', {
          'algo_version': kAlgoVersion,
          'source': 'band',
        });
        if (kind == 'import') {
          await db.update(
            'metric_series_version',
            {'source': 'import'},
            where: 'date = ?',
            whereArgs: ['2026-12-02'],
          );
        } else if (kind == 'future') {
          await db.update(
            'metric_series_version',
            {'algo_version': kAlgoVersion + 1},
            where: 'date = ?',
            whereArgs: ['2026-12-02'],
          );
          await db.update(
            'day_result',
            {'algo_version': kAlgoVersion + 1},
            where: 'day_id = ?',
            whereArgs: ['2026-12-02'],
          );
        } else {
          await db.update(
            'day_result',
            {
              if (kind == 'skipped') 'skipped': 1,
              if (kind == 'partial') 'partial': 1,
              if (kind == 'mismatch') 'algo_version': kAlgoVersion - 1,
            },
            where: 'day_id = ?',
            whereArgs: ['2026-12-02'],
          );
        }
        expect(await read(), isNull, reason: kind);
      }
      expect(
        await loadBaselineSleepBreathingEstimate(
          '2026-12-03',
          trackingStart: DateTime(2026, 11, 30),
          executor: db,
        ),
        isNull,
      );
    },
  );
}
