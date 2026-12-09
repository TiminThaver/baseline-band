import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/breathing_status.dart';
import 'package:openstrap_edge/baseline/metric_history.dart';
import 'package:openstrap_edge/compute/derivation_engine.dart'
    show kAlgoVersion;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''CREATE TABLE metric_series_version (
      date TEXT PRIMARY KEY, algo_version INTEGER, source TEXT)''');
    await db.execute('''CREATE TABLE day_result (
      day_id TEXT, algo_version INTEGER, payload_json TEXT,
      partial INTEGER DEFAULT 0, skipped INTEGER DEFAULT 0,
      PRIMARY KEY(day_id, algo_version))''');
  });
  tearDown(() => db.close());

  test(
    'recovery and strain use their own exact saved gates and units',
    () async {
      await db.insert('metric_series_version', {
        'date': '2026-12-02',
        'algo_version': kAlgoVersion,
        'source': 'band',
      });
      await db.insert('day_result', {
        'day_id': '2026-12-02',
        'algo_version': kAlgoVersion,
        'payload_json': jsonEncode({
          'clinical': {
            'readiness_composite': {'note': 'need_baseline:have=2,need=14'},
          },
          'absent_notes': {'strain': 'need_baseline:have=1,need=3'},
        }),
      });
      expect(
        await loadBaselineMetricNote(
          BaselineMetric.recovery,
          '2026-12-02',
          executor: db,
        ),
        'Need 12 more nights',
      );
      expect(
        await loadBaselineMetricNote(
          BaselineMetric.strain,
          '2026-12-02',
          executor: db,
        ),
        'Wear 2 more days to unlock',
      );
      expect(
        await loadBaselineMetricNote(
          BaselineMetric.strain,
          '2026-12-01',
          executor: db,
        ),
        isNull,
      );
    },
  );

  Future<void> add(
    String date,
    int version,
    String? note, {
    String source = 'band',
    bool stamp = true,
    bool partial = false,
    bool skipped = false,
  }) async {
    await db.insert('day_result', {
      'day_id': date,
      'algo_version': version,
      'payload_json': jsonEncode({
        'respiration': {
          'rsa': {'value': '—', 'note': ?note},
        },
      }),
      'partial': partial ? 1 : 0,
      'skipped': skipped ? 1 : 0,
    });
    if (stamp) {
      await db.insert('metric_series_version', {
        'date': date,
        'algo_version': version,
        'source': source,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  test('reads only the exact date and matching band series version', () async {
    const actual = 'HF peak unstable across the window — withheld';
    await add('2026-11-29', kAlgoVersion, 'A different night');
    await add('2026-11-30', kAlgoVersion - 1, actual);
    await add('2026-11-30', kAlgoVersion, 'A different version', stamp: false);
    expect(await loadBaselineBreathingNote('2026-11-30', executor: db), actual);
    expect(await loadBaselineBreathingNote('2026-12-01', executor: db), isNull);
  });

  test(
    'excludes imports, unmatched stamps and future algorithm versions',
    () async {
      await add(
        '2026-11-28',
        kAlgoVersion,
        'Imported estimate',
        source: 'import',
      );
      await add('2026-11-29', kAlgoVersion, 'No stamp', stamp: false);
      await add('2026-11-30', kAlgoVersion + 1, 'Future version');
      for (final date in ['2026-11-28', '2026-11-29', '2026-11-30']) {
        expect(await loadBaselineBreathingNote(date, executor: db), isNull);
      }
    },
  );

  test(
    'incomplete or skipped bundles cannot explain a committed series',
    () async {
      await add(
        '2026-11-29',
        kAlgoVersion,
        'Incomplete analysis',
        partial: true,
      );
      await add('2026-11-30', kAlgoVersion, 'Skipped analysis', skipped: true);
      expect(
        await loadBaselineBreathingNote('2026-11-29', executor: db),
        isNull,
      );
      expect(
        await loadBaselineBreathingNote('2026-11-30', executor: db),
        isNull,
      );
    },
  );

  test(
    'translates known input notes and leaves unknown or missing causes empty',
    () async {
      await add(
        '2026-11-28',
        kAlgoVersion,
        'need_input:name=nn_beats,have=12,need=30',
      );
      await add('2026-11-29', kAlgoVersion, 'unknown_cause');
      await add('2026-11-30', kAlgoVersion, null);
      expect(
        await loadBaselineBreathingNote('2026-11-28', executor: db),
        'Too few clean beat-to-beat intervals to work this out. There were 12, and it needs 30.',
      );
      expect(
        await loadBaselineBreathingNote('2026-11-29', executor: db),
        isNull,
      );
      expect(
        await loadBaselineBreathingNote('2026-11-30', executor: db),
        isNull,
      );
    },
  );

  test(
    'malformed stored data propagates an error for the retry surface',
    () async {
      await add('2026-11-30', kAlgoVersion, null);
      await db.update('day_result', {'payload_json': '{invalid'});
      await expectLater(
        loadBaselineBreathingNote('2026-11-30', executor: db),
        throwsA(isA<DatabaseException>()),
      );
    },
  );
}
