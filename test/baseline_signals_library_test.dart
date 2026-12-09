import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/signals_library.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'package:openstrap_edge/ui2/screens/metric_detail.dart';
import 'support/pair_ui_support.dart';

void main() {
  final start = DateTime(2026, 11, 30);
  double epoch(int day) =>
      DateTime(2026, 12, day, 12).millisecondsSinceEpoch / 1000;
  test(
    'catalogue exposes every supported metric with its existing detail spec',
    () {
      final keys = baselineSignalGroups.values.expand((v) => v).toList();
      expect(keys.length, 22);
      expect(keys, isNot(contains('spo2')));
      expect(keys.toSet().length, keys.length);
      for (final key in keys) {
        expect(specOf(key).chartKey, isNotEmpty);
      }
      expect(
        keys,
        containsAll(['skin_temp', 'brv', 'trimp', 'deep', 'rem', 'wear']),
      );
    },
  );
  test('chart projection respects local dates, finite values and gaps', () {
    final points = baselineLibraryPoints(
      [
        {'t': epoch(3), 'v': 98},
        {'t': epoch(1), 'v': 97},
        {'t': epoch(3), 'v': 99},
        {'t': epoch(2), 'v': double.nan},
        {'t': epoch(2), 'y': 95},
        {'t': 1e100, 'v': 98},
        {'t': epoch(4), 'v': 95},
      ],
      key: 'hrv',
      since: '2026-12-01',
      until: '2026-12-03',
    );
    expect(points.map((p) => p.date), ['2026-12-01', '2026-12-03']);
    expect(points.map((p) => p.value), [97, 99]);
  });
  testWidgets('remaining catalogue rows open their own metrics', (t) async {
    final opened = <String>[];
    await pumpPair(
      t,
      BaselineSignalsLibrary(
        trackingStart: start,
        loader: () async => {},
        onMetric: opened.add,
      ),
      brightness: Brightness.light,
    );
    for (final key in baselineSignalGroups.values.expand((v) => v)) {
      final tile = find.byKey(ValueKey('library-$key'));
      await t.scrollUntilVisible(tile, 180);
      await t.tap(tile);
      await t.pumpAndSettle();
    }
    expect(opened, baselineSignalGroups.values.expand((v) => v).toList());
    expect(t.takeException(), isNull);
  });
  testWidgets('overview hides blood oxygen and preserves Explore', (t) async {
    var all = 0;
    await pumpPair(
      t,
      BaselineView(
        onChat: () {},
        onConnect: () {},
        onSettings: () {},
        onSync: () {},
        onTracker: () {},
        data: BaselineViewData(bandStatus: 'Connected', trackingStart: start),
        onAllSignals: () => all++,
      ),
      brightness: Brightness.light,
    );
    await t.scrollUntilVisible(find.text('Explore your daily signals →'), 180);
    await Scrollable.ensureVisible(
      t.element(find.text('Explore your daily signals →')),
      alignment: .4,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Explore your daily signals →'));
    await t.pumpAndSettle();
    expect(find.text('Blood oxygen'), findsNothing);
    expect(find.byKey(const ValueKey('blood-oxygen-entry')), findsNothing);
    expect(all, 1);
    expect(t.takeException(), isNull);
  });
}
