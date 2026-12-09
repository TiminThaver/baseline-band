import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'support/pair_ui_support.dart';
import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  BaselineViewData oldData() => BaselineViewData(
    now: DateTime(2026, 11, 30, 12),
    bandStatus: 'Connected',
    storedAt: DateTime(2026, 11, 20, 14, 30),
    receivedAt: DateTime(2026, 11, 30, 11, 30),
    trackingStart: DateTime(2026, 11, 30),
  );
  testWidgets(
    'all companion actions work and old observations remain distinct',
    (t) async {
      var connects = 0, syncs = 0, settings = 0, tracker = 0, chat = 0;
      Widget view(BaselineViewData data) => BaselineView(
        data: data,
        onConnect: () => connects++,
        onSync: () => syncs++,
        onSettings: () => settings++,
        onTracker: () => tracker++,
        onChat: () => chat++,
      );
      await pumpPair(
        t,
        view(oldData()),
        brightness: Brightness.light,
        size: const Size(390, 844),
      );
      await t.runAsync(() async {
        final c = t.element(find.byType(BaselineView));
        await precacheImage(
          const AssetImage('assets/baseline/band-hero.png'),
          c,
        );
        await precacheImage(
          const AssetImage('assets/baseline/brand-mark.png'),
          c,
        );
      });
      await t.runAsync(() async {
        await precacheImage(
          const AssetImage('assets/baseline/overview-atmosphere.png'),
          t.element(find.byType(BaselineView)),
        );
      });
      await t.pumpAndSettle();
      expect(find.text('Awaiting a reading'), findsOneWidget);
      expect(find.text('63'), findsNothing);
      await expectLater(
        find.byType(BaselineView),
        matchesGoldenFile('goldens/baseline_band_today.png'),
      );
      await t.tap(find.byTooltip('Band settings'));
      await t.pumpAndSettle();
      expect(settings, 1);
      await t.scrollUntilVisible(find.text('Talk with GPT'), 180);
      await t.tap(find.text('Talk with GPT'));
      await t.pumpAndSettle();
      expect(chat, 1);
      await t.scrollUntilVisible(find.text('Connect Baseline'), 200);
      await t.pumpAndSettle();
      await t.tap(find.text('Connect Baseline'));
      await t.pumpAndSettle();
      expect(connects, 1);
      await t.scrollUntilVisible(find.text('Open my tracker'), 150);
      await t.pumpAndSettle();
      await t.tap(find.text('Open my tracker'));
      expect(tracker, 1);
      await t.tap(find.text('History'));
      await t.pumpAndSettle();
      expect(find.text('Latest stored observation'), findsOneWidget);
      expect(find.text('Phone last received data'), findsOneWidget);
      final material = MaterialLocalizations.of(
        t.element(find.byType(BaselineView)),
      );
      expect(
        find.textContaining(material.formatShortDate(DateTime(2026, 11, 20))),
        findsOneWidget,
      );
      expect(
        find.textContaining(material.formatShortDate(DateTime(2026, 11, 30))),
        findsWidgets,
      );
      await expectLater(
        find.byType(BaselineView),
        matchesGoldenFile('goldens/baseline_band_connection.png'),
      );
      expect(t.takeException(), isNull);
      await pumpPair(
        t,
        view(
          BaselineViewData(
            heartRate: 62,
            bandStatus: 'Connected',
            trackingStart: DateTime(2026, 11, 30),
            linked: true,
            queued: 2,
          ),
        ),
        brightness: Brightness.light,
        size: const Size(390, 844),
      );
      await t.tap(find.text('Overview'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Sync band and send'));
      expect(syncs, 1);
      expect(find.text('2 batches waiting to send'), findsOneWidget);
      await t.tap(find.text('History'));
      await t.pumpAndSettle();
      expect(find.text('No upload confirmed yet'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'large text on a narrow phone remains scrollable and actionable',
    (t) async {
      await pumpPair(
        t,
        BaselineView(
          data: oldData(),
          onConnect: () {},
          onSync: () {},
          onSettings: () {},
          onTracker: () {},
          onChat: () {},
        ),
        brightness: Brightness.light,
        textScale: 1.5,
        size: const Size(320, 700),
      );
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(find.text('Connect Baseline'), 150);
      await t.pumpAndSettle();
      await t.tap(find.text('Connect Baseline'));
      expect(t.takeException(), isNull);
      await t.tap(find.text('History'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
}
