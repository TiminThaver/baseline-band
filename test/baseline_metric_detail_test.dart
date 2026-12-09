import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/metric_detail.dart';
import 'package:openstrap_edge/baseline/metric_history.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'package:openstrap_edge/baseline/breathing_windows.dart';
import 'package:openstrap_edge/baseline/sleep_breathing_summary.dart';
import 'support/pair_ui_support.dart';
import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  testWidgets(
    'overview labels sleep estimate separately and prefers a present whole-night rate',
    (t) async {
      const estimate = BaselineSleepBreathingEstimate(
        date: '2026-12-02',
        medianBrpm: 19.3,
        sampleCount: 31,
        firstWindowEndSec: 1,
        lastWindowEndSec: 2,
        windows: [],
      );
      Widget view(Map<String, num> signals) => BaselineView(
        data: BaselineViewData(
          now: DateTime(2026, 12, 2),
          bandStatus: 'Connected',
          trackingStart: DateTime(2026, 11, 30),
          signals: signals,
          sleepBreathingEstimate: estimate,
        ),
        onConnect: () {},
        onSync: () {},
        onSettings: () {},
        onTracker: () {},
        onChat: () {},
      );
      await pumpPair(t, view({}), brightness: Brightness.light);
      expect(find.text('19.3'), findsOneWidget);
      expect(find.textContaining('Sleep-window estimate'), findsOneWidget);
      await pumpPair(
        t,
        view({'respiratory_rate': 16}),
        brightness: Brightness.light,
      );
      expect(find.text('16.0'), findsOneWidget);
      expect(find.text('19.3'), findsNothing);
      expect(find.textContaining('Sleep-window estimate'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'sleep estimate is prominent while whole-night quality stays separately unavailable',
    (t) async {
      final first = DateTime(2026, 12, 2, 2, 34).millisecondsSinceEpoch ~/ 1000;
      final last = DateTime(2026, 12, 2, 6, 26).millisecondsSinceEpoch ~/ 1000;
      final estimate = BaselineSleepBreathingEstimate(
        date: '2026-12-02',
        medianBrpm: 19.3,
        sampleCount: 31,
        firstWindowEndSec: first,
        lastWindowEndSec: last,
        windows: [BaselineBreathingWindow(last, 19.2)],
      );
      await pumpPair(
        t,
        BaselineMetricDetail(
          metric: BaselineMetric.breathing,
          trackingStart: DateTime(2026, 11, 30),
          now: DateTime(2026, 12, 2),
          loader: () async => [
            const BaselineMetricDay(date: '2026-12-02', signals: {}),
          ],
          breathingNoteLoader: (_) async =>
              'HF peak unstable across sub-windows — 35 of 83',
          breathingWindowsLoader: (_) async => const [],
          sleepBreathingLoader: (_) async => estimate,
        ),
        brightness: Brightness.light,
      );
      await t.pumpAndSettle();
      expect(find.text('19.3'), findsOneWidget);
      expect(
        find.textContaining('Median of 31 accepted estimates'),
        findsOneWidget,
      );
      expect(
        t.widget<Text>(find.byKey(const ValueKey('metric-detail-value'))).data,
        '—',
      );
      expect(
        find.text('HF peak unstable across sub-windows — 35 of 83'),
        findsNothing,
      );
      expect(find.text('Whole-night estimate unavailable'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'qualified breathing windows remain separate from an absent overnight rate',
    (t) async {
      Future<void> show(List<BaselineBreathingWindow> windows) => pumpPair(
        t,
        BaselineMetricDetail(
          key: ValueKey(windows.length),
          metric: BaselineMetric.breathing,
          trackingStart: DateTime(2026, 12, 2),
          now: DateTime(2026, 12, 2, 14),
          loader: () async => [
            const BaselineMetricDay(date: '2026-12-02', signals: {}),
          ],
          breathingNoteLoader: (_) async => 'Overnight signal was unstable.',
          breathingWindowsLoader: (_) async => windows,
          sleepBreathingLoader: (_) async => null,
        ),
        brightness: Brightness.light,
      );
      await show([
        BaselineBreathingWindow(
          DateTime(2026, 12, 2, 9).millisecondsSinceEpoch ~/ 1000,
          15.2,
        ),
      ]);
      await t.pumpAndSettle();
      expect(find.text('15.2 breaths / min'), findsOneWidget);
      expect(find.text('Overnight signal was unstable.'), findsOneWidget);
      expect(
        t.widget<Text>(find.byKey(const ValueKey('metric-detail-value'))).data,
        '—',
      );
      await show([]);
      await t.pumpAndSettle();
      expect(
        find.text('No qualified breathing windows were saved for this day.'),
        findsOneWidget,
      );
      expect(find.text('15.2 breaths / min'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  test('history uses the same bounded band-only values as the overview', () {
    final days = baselineMetricDays(
      [
        {
          'date': '2026-11-30',
          'source': 'band',
          'hrv': 47,
          'resting_hr': 67,
          'sleep_min': 283,
          'resp_rate': null,
          'deep_min': 40,
          'algo_version': 85,
        },
        {'date': '2026-11-29', 'source': 'band', 'hrv': 100},
        {'date': '2026-12-01', 'source': 'band', 'hrv': 100},
        {'date': '2026-11-30', 'source': 'import', 'hrv': 100},
        {
          'date': '2026-11-30',
          'source': 'band',
          'hrv': double.nan,
          'resting_hr': 300,
        },
      ],
      '2026-11-30',
      '2026-11-30',
    );
    expect(days, hasLength(1));
    expect(days.single.signals['hrv_rmssd'], 47);
    expect(days.single.signals['respiratory_rate'], isNull);
    expect(days.single.algorithmVersion, 85);
    expect(days.single.sleepDetails['deep_min'], 40);
    expect(days.single.sleepDetails['rem_min'], isNull);
    expect(BaselineMetric.sleep.format(299.8), '5h 0m');
  });

  testWidgets(
    'all ten signal cards are actionable, including absent scores and breathing',
    (t) async {
      final selected = <BaselineMetric>[];
      await pumpPair(
        t,
        BaselineView(
          data: BaselineViewData(
            bandStatus: 'Connected',
            trackingStart: DateTime(2026, 11, 30),
          ),
          onConnect: () {},
          onSync: () {},
          onSettings: () {},
          onTracker: () {},
          onChat: () {},
          onMetric: selected.add,
        ),
        brightness: Brightness.light,
      );
      for (final metric in BaselineMetric.values) {
        final tile = find.byKey(ValueKey('metric-${metric.key}'));
        await t.ensureVisible(tile);
        await t.tap(tile);
        await t.pump();
      }
      expect(selected, BaselineMetric.values);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'score details switch their saved reasons without reusing a different metric',
    (t) async {
      await pumpPair(
        t,
        BaselineMetricDetail(
          metric: BaselineMetric.recovery,
          trackingStart: DateTime(2026, 12, 2),
          now: DateTime(2026, 12, 2, 14),
          loader: () async => [
            const BaselineMetricDay(date: '2026-12-02', signals: {}),
          ],
          metricNoteLoader: (metric, date) async =>
              metric == BaselineMetric.recovery
              ? 'Need 12 more nights'
              : 'Wear 2 more days to unlock',
        ),
        brightness: Brightness.light,
      );
      await t.pumpAndSettle();
      expect(find.text('Need 12 more nights'), findsOneWidget);
      final strain = find.widgetWithText(ChoiceChip, 'Strain');
      await t.ensureVisible(strain);
      await t.tap(strain);
      await t.pumpAndSettle();
      expect(find.text('Wear 2 more days to unlock'), findsOneWidget);
      expect(find.text('Need 12 more nights'), findsNothing);
      expect(BaselineMetric.strain.format(8.44), '8.4');
      expect(BaselineMetric.recovery.format(72.8), '73');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'detail keeps missing days empty, switches metric and supports narrow large text',
    (t) async {
      await pumpPair(
        t,
        BaselineMetricDetail(
          metric: BaselineMetric.sleep,
          trackingStart: DateTime(2026, 11, 24),
          now: DateTime(2026, 11, 30),
          breathingNoteLoader: (_) async =>
              'Not enough usable overnight intervals.',
          breathingWindowsLoader: (_) async => const [],
          sleepBreathingLoader: (_) async => null,
          loader: () async => [
            const BaselineMetricDay(
              date: '2026-11-30',
              signals: {'sleep_duration': 283, 'hrv_rmssd': 47},
              sleepDetails: {'deep_min': 40},
              algorithmVersion: 85,
            ),
          ],
        ),
        brightness: Brightness.light,
        size: const Size(320, 740),
        textScale: 1.5,
      );
      expect(
        t.widget<Text>(find.byKey(const ValueKey('metric-detail-value'))).data,
        '4h 43m',
      );
      final breathing = find.widgetWithText(ChoiceChip, 'Breathing');
      await t.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(-350, 0),
      );
      await t.pumpAndSettle();
      await t.tap(breathing);
      await t.pumpAndSettle();
      expect(find.text('No reading recorded for this day'), findsOneWidget);
      expect(
        find.text('Not enough usable overnight intervals.'),
        findsOneWidget,
      );
      await t.scrollUntilVisible(
        find.text('30D'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text('30D'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('No readings for this period'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'signed relative skin trend keeps baseline count and readable history',
    (t) async {
      await pumpPair(
        t,
        BaselineMetricDetail(
          metric: BaselineMetric.skinTemperature,
          trackingStart: DateTime(2026, 11, 30),
          now: DateTime(2026, 12, 3),
          loader: () async => const [
            BaselineMetricDay(
              date: '2026-12-02',
              signals: {'skin_temperature_deviation': -0.72},
              skinBaselineNights: 6,
            ),
            BaselineMetricDay(
              date: '2026-12-03',
              signals: {'skin_temperature_deviation': -0.42},
              skinBaselineNights: 7,
            ),
          ],
        ),
        brightness: Brightness.light,
        size: const Size(390, 844),
      );
      expect(find.text('-0.42'), findsWidgets);
      expect(find.text('SD from your baseline'), findsOneWidget);
      expect(find.text('Personal baseline: 7 usable nights'), findsOneWidget);
      expect(t.takeException(), isNull);
      await expectLater(
        find.byType(BaselineMetricDetail),
        matchesGoldenFile('goldens/baseline_metric_skin.png'),
      );
      expect(BaselineMetric.skinTemperature.format(0.42), '+0.42');
      expect(BaselineMetric.skinTemperature.format(null), '—');
    },
  );

  testWidgets('metric detail glass layout stays readable for sleep and HRV', (
    t,
  ) async {
    await pumpPair(
      t,
      BaselineMetricDetail(
        metric: BaselineMetric.sleep,
        trackingStart: DateTime(2026, 11, 30),
        now: DateTime(2026, 11, 30),
        loader: () async => [
          const BaselineMetricDay(
            date: '2026-11-30',
            signals: {
              'sleep_duration': 283,
              'hrv_rmssd': 47,
              'resting_heart_rate': 67,
            },
          ),
        ],
      ),
      brightness: Brightness.light,
      size: const Size(390, 844),
    );
    await expectLater(
      find.byType(BaselineMetricDetail),
      matchesGoldenFile('goldens/baseline_metric_sleep.png'),
    );
    await t.tap(find.widgetWithText(ChoiceChip, 'HRV'));
    await t.pumpAndSettle();
    await expectLater(
      find.byType(BaselineMetricDetail),
      matchesGoldenFile('goldens/baseline_metric_hrv.png'),
    );
  });

  testWidgets(
    'load failure is a retryable error rather than an empty reading',
    (t) async {
      var attempts = 0;
      await pumpPair(
        t,
        BaselineMetricDetail(
          metric: BaselineMetric.hrv,
          trackingStart: DateTime(2026, 11, 30),
          now: DateTime(2026, 11, 30),
          loader: () async {
            if (++attempts == 1) throw StateError('fixture');
            return [
              const BaselineMetricDay(
                date: '2026-11-30',
                signals: {'hrv_rmssd': 47},
              ),
            ];
          },
        ),
        brightness: Brightness.light,
      );
      expect(find.text('Readings could not be loaded'), findsOneWidget);
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.text('47'), findsWidgets);
      expect(attempts, 2);
      expect(t.takeException(), isNull);
    },
  );
}
