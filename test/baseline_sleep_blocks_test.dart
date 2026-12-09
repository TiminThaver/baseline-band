import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/metric_detail.dart';
import 'package:openstrap_edge/baseline/metric_history.dart';
import 'package:openstrap_edge/baseline/sleep_blocks.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'package:openstrap_edge/compute/derivation_engine.dart'
    show kAlgoVersion;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'support/bundled_fonts.dart';
import 'support/pair_ui_support.dart';

// Synthetic sleep; no user records.
int at(int day, int h, [int m = 0]) =>
    DateTime(2026, 4, day, h, m).millisecondsSinceEpoch ~/ 1000;
Map<String, Object?> period(int on, int off, int? minutes) => {
  'is_main': true,
  'onset_ts': on,
  'wake_ts': off,
  'duration_min': minutes,
};
String json(List<Map<String, Object?>> p) => jsonEncode({'periods': p});
int total(List<BaselineSleepBlock> b) => b.fold(0, (s, x) => s + x.minutes);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  test('an afternoon sleep and the following morning sleep are combined', () {
    final b = combineSleepBlocks({
      '2026-04-10': json([period(at(10, 15), at(10, 21), 280)]),
      '2026-04-11': json([period(at(11, 5), at(11, 8, 30), 140)]),
    }, '2026-04-11');
    expect(b, hasLength(2));
    expect(total(b), 420);
    expect(b.first.start, DateTime(2026, 4, 10, 15));
  });
  test('a normal previous night is never added to last night', () {
    final b = combineSleepBlocks({
      '2026-04-10': json([period(at(9, 23), at(10, 7), 450)]),
      '2026-04-11': json([period(at(10, 23), at(11, 7), 440)]),
    }, '2026-04-11');
    expect(total(b), 440);
  });
  test('without a sleep today nothing older is substituted', () {
    final b = combineSleepBlocks({
      '2026-04-10': json([period(at(10, 15), at(10, 21), 280)]),
      '2026-04-11': json([]),
    }, '2026-04-11');
    expect(b, isEmpty);
  });
  test('a block with no measured duration withholds the combined total', () {
    final b = combineSleepBlocks({
      '2026-04-10': json([period(at(10, 15), at(10, 21), null)]),
      '2026-04-11': json([period(at(11, 5), at(11, 8, 30), 140)]),
    }, '2026-04-11');
    expect(b, isEmpty);
  });
  test('overlapping blocks are not counted twice', () {
    final b = combineSleepBlocks({
      '2026-04-11': json([
        period(at(11, 1), at(11, 8), 400),
        period(at(11, 7), at(11, 7, 40), 35),
      ]),
    }, '2026-04-11');
    expect(total(b), 400);
  });
  test('missing or malformed stored periods are ignored', () {
    final b = combineSleepBlocks({
      '2026-04-10': 'not json',
      '2026-04-11': json([period(at(11, 5), at(11, 8, 30), 140)]),
    }, '2026-04-11');
    expect(total(b), 140);
    expect(combineSleepBlocks({'2026-04-11': null}, '2026-04-11'), isEmpty);
  });

  group('stored periods', () {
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
    Future<void> add(
      String day,
      int version,
      int on,
      int off,
      int minutes, {
      String source = 'band',
      int partial = 0,
    }) async {
      await db.insert('day_result', {
        'day_id': day,
        'algo_version': version,
        'payload_json': jsonEncode({
          'sleep_periods': {
            'periods': [period(on, off, minutes)],
          },
        }),
        'partial': partial,
      });
      await db.insert('metric_series_version', {
        'date': day,
        'algo_version': version,
        'source': source,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }

    Future<int> load({String firstDay = '2026-04-01'}) async => total(
      await loadBaselineSleepBlocks(
        '2026-04-11',
        firstDay: firstDay,
        executor: db,
      ),
    );
    test('uses the displayed version, not a superseded one', () async {
      await add('2026-04-10', kAlgoVersion, at(10, 15), at(10, 21), 280);
      await add('2026-04-11', kAlgoVersion - 1, at(11, 5), at(11, 8), 99);
      await add('2026-04-11', kAlgoVersion, at(11, 5), at(11, 8, 30), 140);
      expect(await load(), 420);
    });
    test('excludes days before first wear', () async {
      await add('2026-04-10', kAlgoVersion, at(10, 15), at(10, 21), 280);
      await add('2026-04-11', kAlgoVersion, at(11, 5), at(11, 8, 30), 140);
      expect(await load(firstDay: '2026-04-11'), 140);
    });
    test('excludes imported and partial days', () async {
      await add(
        '2026-04-10',
        kAlgoVersion,
        at(10, 15),
        at(10, 21),
        280,
        source: 'import',
      );
      await add(
        '2026-04-11',
        kAlgoVersion,
        at(11, 5),
        at(11, 8, 30),
        140,
        partial: 1,
      );
      expect(await load(), 0);
    });
  });

  final two = [
    BaselineSleepBlock(
      start: DateTime(2026, 4, 10, 15),
      end: DateTime(2026, 4, 10, 21),
      minutes: 280,
    ),
    BaselineSleepBlock(
      start: DateTime(2026, 4, 11, 5),
      end: DateTime(2026, 4, 11, 8, 30),
      minutes: 140,
    ),
  ];
  Widget overview(List<BaselineSleepBlock> blocks) => BaselineView(
    data: BaselineViewData(
      now: DateTime(2026, 4, 11, 9),
      bandStatus: 'Connected',
      trackingStart: DateTime(2026, 4, 1),
      signals: const {'sleep_duration': 140},
      sleepBlocks: blocks,
    ),
    onConnect: () {},
    onSync: () {},
    onSettings: () {},
    onTracker: () {},
    onChat: () {},
  );
  testWidgets('the sleep tile shows the combined total', (t) async {
    await pumpPair(t, overview(two), brightness: Brightness.light);
    expect(find.text('7h 0m'), findsOneWidget);
    expect(find.text('2 sleeps · 24 hours'), findsOneWidget);
    expect(find.text('2h 20m'), findsNothing);
  });
  testWidgets('a single sleep leaves the tile as it was', (t) async {
    await pumpPair(t, overview(two.sublist(1)), brightness: Brightness.light);
    expect(find.text('2h 20m'), findsOneWidget);
    expect(find.text('2 sleeps · 24 hours'), findsNothing);
    expect(find.text('7h 0m'), findsNothing);
  });
  Widget detail({String? date}) => BaselineMetricDetail(
    metric: BaselineMetric.sleep,
    trackingStart: DateTime(2026, 4, 1),
    now: DateTime(2026, 4, 11, 9),
    initialDate: date,
    sleepBlocks: two,
    loader: () async => const [
      BaselineMetricDay(date: '2026-04-10', signals: {'sleep_duration': 280}),
      BaselineMetricDay(date: '2026-04-11', signals: {'sleep_duration': 140}),
    ],
  );
  String value(WidgetTester t) =>
      t.widget<Text>(find.byKey(const ValueKey('metric-detail-value'))).data!;
  testWidgets('today lists each sleep behind the combined total', (t) async {
    await pumpPair(
      t,
      detail(),
      brightness: Brightness.light,
      size: const Size(320, 740),
      textScale: 1.5,
    );
    expect(value(t), '7h 0m');
    expect(find.byKey(const ValueKey('sleep-block-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('sleep-block-1')), findsOneWidget);
    expect(find.text('4h 40m'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  testWidgets('an earlier day keeps its own value', (t) async {
    await pumpPair(t, detail(date: '2026-04-10'), brightness: Brightness.light);
    expect(value(t), '4h 40m');
    expect(find.byKey(const ValueKey('sleep-block-0')), findsNothing);
  });
}
