import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/explore.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'package:openstrap_edge/baseline/liquid_glass_dock.dart';
import 'support/pair_ui_support.dart';

import 'support/bundled_fonts.dart';

Widget still(Widget child) => TickerMode(enabled: false, child: child);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  final firstWear = DateTime(2026, 11, 30);
  test(
    'every surfaced feature has an existing destination; removed oxygen stays out',
    () {
      expect(BaselineFeature.values, [
        BaselineFeature.signals,
        BaselineFeature.exercise,
        BaselineFeature.timeline,
        BaselineFeature.sleep,
        BaselineFeature.recovery,
        BaselineFeature.strain,
        BaselineFeature.alarm,
        BaselineFeature.breathe,
        BaselineFeature.devices,
      ]);
      for (final feature in BaselineFeature.values) {
        expect(feature.destination(firstWear), isA<Widget>());
      }
      expect(
        BaselineFeature.values.any(
          (f) => f.title.toLowerCase().contains('oxygen'),
        ),
        false,
      );
    },
  );
  testWidgets('focused Explore uses Overview styling and every row opens', (
    t,
  ) async {
    final opened = <BaselineFeature>[];
    await pumpPair(
      t,
      still(BaselineExplore(trackingStart: firstWear, onOpen: opened.add)),
      brightness: Brightness.light,
      size: const Size(390, 844),
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Local medication log'), findsNothing);
    expect(find.text('Review detected activity'), findsNothing);
    await expectLater(
      find.byType(BaselineExplore),
      matchesGoldenFile('goldens/baseline_explore.png'),
    );
    for (final feature in BaselineFeature.values) {
      final item = find.byKey(ValueKey('feature-${feature.name}'));
      await t.scrollUntilVisible(
        item,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(item);
      await t.pumpAndSettle();
    }
    expect(opened, BaselineFeature.values);
    await expectLater(
      find.byType(BaselineExplore),
      matchesGoldenFile('goldens/baseline_explore_tools.png'),
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('Explore stays readable on a narrow phone with large text', (
    t,
  ) async {
    final opened = <BaselineFeature>[];
    await pumpPair(
      t,
      still(BaselineExplore(trackingStart: firstWear, onOpen: opened.add)),
      brightness: Brightness.light,
      size: const Size(320, 700),
      textScale: 1.5,
    );
    for (final feature in BaselineFeature.values) {
      final item = find.byKey(ValueKey('feature-${feature.name}'));
      await t.scrollUntilVisible(
        item,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(item);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    expect(opened, BaselineFeature.values);
  });

  testWidgets(
    'four-button dock remains usable on a narrow phone with large text',
    (t) async {
      var explore = 0, chat = 0;
      await pumpPair(
        t,
        BaselineView(
          data: BaselineViewData(
            bandStatus: 'Connected',
            trackingStart: firstWear,
          ),
          onConnect: () {},
          onSync: () {},
          onSettings: () {},
          onTracker: () {},
          onChat: () => chat++,
          onExplore: () => explore++,
        ),
        brightness: Brightness.light,
        size: const Size(320, 700),
        textScale: 1.5,
      );
      expect(
        t
            .widget<BaselineLiquidGlassDock>(
              find.byType(BaselineLiquidGlassDock),
            )
            .itemCount,
        4,
      );
      await t.tap(find.text('Explore'));
      await t.tap(find.text('Talk with GPT'));
      expect(explore, 1);
      expect(chat, 1);
      expect(t.takeException(), isNull);
    },
  );
}
