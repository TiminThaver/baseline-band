// Actual Flutter widget rendering of a fresh standalone install, without data.
// The widget harness uses the band's Flutter fallback, not native SceneKit.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/explore.dart';
import 'package:openstrap_edge/baseline/view.dart';
import '../test/support/bundled_fonts.dart';
import '../test/support/pair_ui_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  testWidgets('capture fresh standalone screens', (t) async {
    const outputPath = String.fromEnvironment('QA_CAPTURE_DIR');
    if (outputPath.isEmpty) throw StateError('Set QA_CAPTURE_DIR');
    final output = Directory(outputPath)..createSync(recursive: true);
    const key = ValueKey('standalone-preview');
    Future<void> capture(String name) async {
      final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '${output.path}/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    final start = DateTime(2026, 12, 7);
    await pumpPair(
      t,
      RepaintBoundary(
        key: key,
        child: BaselineView(
          standalone: true,
          data: BaselineViewData(
            now: start,
            bandStatus: 'Not connected',
            trackingStart: start,
          ),
          onConnect: () {},
          onSync: () {},
          onSettings: () {},
          onTracker: () {},
          onChat: () {},
        ),
      ),
      brightness: Brightness.light,
      size: const Size(390, 844),
    );
    await t.runAsync(() async {
      final context = t.element(find.byType(BaselineView));
      for (final name in [
        'band-hero.png',
        'brand-mark.png',
        'overview-atmosphere.png',
      ]) {
        await precacheImage(AssetImage('assets/baseline/$name'), context);
      }
    });
    await t.pumpAndSettle();
    await capture('overview');
    await t.tap(find.text('History'));
    await t.pumpAndSettle();
    await capture('history');
    await pumpPair(
      t,
      RepaintBoundary(
        key: key,
        child: BaselineExplore(trackingStart: start),
      ),
      brightness: Brightness.light,
      size: const Size(390, 844),
    );
    await capture('explore');
    expect(t.takeException(), isNull);
  });
}
