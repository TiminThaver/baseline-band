import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/breathing_windows.dart';
import 'package:openstrap_edge/compute/derivation_engine.dart'
    show kAlgoVersion;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  final start = DateTime(2026, 12, 2).millisecondsSinceEpoch ~/ 1000;
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute(
      'CREATE TABLE metric_series_version (date TEXT PRIMARY KEY, algo_version INTEGER, source TEXT)',
    );
    await db.execute(
      'CREATE TABLE day_result (day_id TEXT, algo_version INTEGER, payload_json TEXT, partial INTEGER DEFAULT 0, skipped INTEGER DEFAULT 0)',
    );
  });
  tearDown(() => db.close());
  Future<void> add(
    Object curve, {
    String source = 'band',
    int version = kAlgoVersion,
    int? resultVersion,
    int partial = 0,
    int skipped = 0,
  }) async {
    await db.delete('metric_series_version');
    await db.delete('day_result');
    await db.insert('metric_series_version', {
      'date': '2026-12-02',
      'algo_version': version,
      'source': source,
    });
    await db.insert('day_result', {
      'day_id': '2026-12-02',
      'algo_version': resultVersion ?? version,
      'partial': partial,
      'skipped': skipped,
      'payload_json': jsonEncode({
        'series': {'resp_day': curve},
      }),
    });
  }

  test(
    'legacy, grid and offset windows keep real timestamps and return newest six',
    () async {
      for (final curve in [
        [
          for (var i = 0; i < 10; i++) {'t': start + i * 300, 'v': 15.2},
        ],
        {'t0': start, 'dt': 300, 'v': List.filled(10, 15.2)},
        {
          't0': start,
          'to': [for (var i = 0; i < 10; i++) i * 300],
          'v': List.filled(10, 15.2),
        },
      ]) {
        await add(curve);
        final windows = await loadBaselineBreathingWindows(
          '2026-12-02',
          executor: db,
        );
        expect(windows, hasLength(6));
        expect(windows.first.epochSeconds, start + 2700);
        expect(windows.first.breathsPerMinute, 15.2);
        expect(windows.last.epochSeconds, start + 1200);
      }
    },
  );

  test(
    'invalid, cross-day, duplicate and unqualified provenance never supply a rate',
    () async {
      final points = [
        {'t': start - 1, 'v': 15},
        {'t': start + 86400, 'v': 15},
        {'t': start + 300, 'v': 14},
        {'t': start + 300, 'v': 15.2},
        {'t': start + 600, 'v': 31},
        {'t': start + 900, 'v': '15'},
        {'t': start + 1200.5, 'v': 15},
        {'t': start + 1500, 'v': 5},
      ];
      await add(points);
      var windows = await loadBaselineBreathingWindows(
        '2026-12-02',
        executor: db,
      );
      expect(windows, hasLength(1));
      expect(windows.single.breathsPerMinute, 15.2);
      expect(
        await loadBaselineBreathingWindows('2026-12-01', executor: db),
        isEmpty,
      );
      for (final kind in [
        'import',
        'future',
        'mismatch',
        'partial',
        'skipped',
      ]) {
        await add(
          points,
          source: kind == 'import' ? 'import' : 'band',
          version: kind == 'future' ? kAlgoVersion + 1 : kAlgoVersion,
          resultVersion: kind == 'mismatch' ? kAlgoVersion - 1 : null,
          partial: kind == 'partial' ? 1 : 0,
          skipped: kind == 'skipped' ? 1 : 0,
        );
        windows = await loadBaselineBreathingWindows(
          '2026-12-02',
          executor: db,
        );
        expect(windows, isEmpty, reason: kind);
      }
    },
  );
}
