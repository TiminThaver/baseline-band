// Render the actual Flutter UI for owner review. Overview values reuse the
// existing selected-design QA fixture; they are not a live device readback.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/explore.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'package:openstrap_edge/baseline/metric_history.dart';
import 'package:openstrap_edge/baseline/sleep_breathing_summary.dart';
import '../test/support/pair_ui_support.dart';
import '../test/support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  testWidgets('render blue Overview and rose Explore motion for review', (
    t,
  ) async {
    final output = Directory('design/qa/lava-preview').absolute;
    output.createSync(recursive: true);
    debugPrint('Preview directory: ${output.path}');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    Future<void> capture(Finder finder, String path) async {
      final boundary = t.renderObject<RenderRepaintBoundary>(finder);
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(path).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    for (final name in ['overview', 'explore']) {
      final frames = Directory('${output.path}/frames-$name');
      final backgrounds = Directory('${output.path}/backgrounds-$name');
      frames.createSync(recursive: true);
      backgrounds.createSync(recursive: true);
      final screen = name == 'explore'
          ? BaselineExplore(trackingStart: DateTime(2026, 11, 30))
          : BaselineView(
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
            );
      await pumpPair(
        t,
        RepaintBoundary(key: ValueKey('preview-$name'), child: screen),
        brightness: Brightness.light,
        size: const Size(390, 844),
        animateBackground: true,
        settle: false,
      );
      if (name == 'overview') {
        await t.runAsync(() async {
          final context = t.element(find.byType(BaselineView));
          for (final asset in ['brand-mark.png', 'band-hero.png']) {
            await precacheImage(AssetImage('assets/baseline/$asset'), context);
          }
        });
        await t.pump();
      }
      for (var frame = 0; frame < 144; frame++) {
        final file = '${frames.path}/${frame.toString().padLeft(3, '0')}.png';
        await capture(find.byKey(ValueKey('preview-$name')), file);
        if (frame == 24) {
          File(file).copySync('${output.path}/$name.png');
        }
        if (frame % 12 == 0) {
          await capture(
            find.byKey(const ValueKey('lava-atmosphere')).first,
            '${backgrounds.path}/${frame.toString().padLeft(3, '0')}.png',
          );
        }
        await t.pump(const Duration(microseconds: 83333));
      }
      if (name == 'overview') {
        await t.tap(find.text('History'));
        await t.pump(const Duration(milliseconds: 500));
      } else {
        await t.scrollUntilVisible(
          find.byKey(const ValueKey('feature-devices')),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pump();
      }
      await capture(
        find.byKey(ValueKey('preview-$name')),
        '${output.path}/${name == 'overview' ? 'history' : 'explore-tools'}.png',
      );
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
  });
}
