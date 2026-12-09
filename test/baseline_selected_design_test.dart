import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'package:openstrap_edge/baseline/mini_trend.dart';
import 'package:openstrap_edge/baseline/sleep_breathing_summary.dart';
import 'package:openstrap_edge/baseline/metric_history.dart';
import 'support/pair_ui_support.dart';
import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  testWidgets(
    'selected overview uses saved trends and preserves history navigation',
    (t) async {
      var selected = <BaselineMetric>[];
      await pumpPair(
        t,
        BaselineView(
          data: BaselineViewData(
            now: DateTime(2026, 12, 3, 8),
            heartRate: 72,
            battery: 77,
            bandConnected: true,
            bandStatus: 'Connected',
            linked: true,
            trackingStart: DateTime(2026, 11, 30),
            sleepBreathingEstimate: const BaselineSleepBreathingEstimate(
              date: '2026-12-03',
              medianBrpm: 19.3,
              sampleCount: 31,
              firstWindowEndSec: 1,
              lastWindowEndSec: 2,
              windows: [],
            ),
            signals: const {
              'sleep_duration': 408,
              'hrv_rmssd': 61,
              'resting_heart_rate': 56,
            },
            historyDays: const [
              BaselineMetricDay(
                date: '2026-12-01',
                signals: {
                  'sleep_duration': 390,
                  'hrv_rmssd': 58,
                  'resting_heart_rate': 60,
                },
              ),
              BaselineMetricDay(
                date: '2026-12-02',
                signals: {
                  'sleep_duration': 430,
                  'hrv_rmssd': 54,
                  'resting_heart_rate': 58,
                },
              ),
            ],
          ),
          onConnect: () {},
          onSync: () {},
          onSettings: () {},
          onTracker: () {},
          onChat: () {},
          onExplore: () {},
          onMetric: selected.add,
        ),
        brightness: Brightness.light,
        size: const Size(390, 844),
      );
      await t.runAsync(() async {
        final context = t.element(find.byType(BaselineView));
        for (final asset in [
          'brand-mark.png',
          'band-hero.png',
          'overview-atmosphere.png',
        ]) {
          await precacheImage(AssetImage('assets/baseline/$asset'), context);
        }
      });
      await t.pumpAndSettle();
      final trends = t
          .widgetList<BaselineMiniTrend>(find.byType(BaselineMiniTrend))
          .toList();
      expect(trends[1].values, [null, null, null, null, 58, 54, 61]);
      expect(
        trends.where((t) => t.label.startsWith('Breathing')),
        isEmpty,
        reason: 'No breathing waveform is invented for a sleep-window summary.',
      );
      expect(find.textContaining('sample data'), findsNothing);
      await expectLater(
        find.byType(BaselineView),
        matchesGoldenFile('goldens/baseline_selected_overview.png'),
      );
      await t.tap(find.byKey(const ValueKey('metric-hrv_rmssd')));
      expect(selected, [BaselineMetric.hrv]);
      await t.tap(find.text('View history →'));
      await t.pumpAndSettle();
      expect(find.text('Reading history'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'live chart adds only timestamped observations and clears on disconnect',
    (t) async {
      final at = DateTime(2026, 12, 3, 8);
      Future<void> show(int hr, DateTime stamp, {bool connected = true}) async {
        await t.pumpWidget(
          MaterialApp(
            home: BaselineView(
              data: BaselineViewData(
                heartRate: hr,
                heartRateAt: stamp,
                bandConnected: connected,
                bandStatus: connected ? 'Connected' : 'Disconnected',
                trackingStart: DateTime(2026, 11, 30),
              ),
              onConnect: () {},
              onSync: () {},
              onSettings: () {},
              onTracker: () {},
              onChat: () {},
            ),
          ),
        );
        await t.pump();
      }

      List<double?> live() => t
          .widgetList<BaselineMiniTrend>(find.byType(BaselineMiniTrend))
          .where((w) => w.label.startsWith('Observed heart rate'))
          .single
          .values;
      await show(72, at);
      expect(live(), [72]);
      await show(72, at);
      expect(live(), [72]);
      await show(75, at.add(const Duration(seconds: 2)));
      expect(live(), [72, 75]);
      await show(75, at.add(const Duration(seconds: 2)), connected: false);
      expect(
        t
            .widgetList<BaselineMiniTrend>(find.byType(BaselineMiniTrend))
            .where((w) => w.label.startsWith('Observed heart rate')),
        isEmpty,
      );
      expect(t.takeException(), isNull);
    },
  );
}
