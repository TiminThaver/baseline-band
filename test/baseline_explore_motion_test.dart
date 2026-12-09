import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/explore.dart';
import 'support/pair_ui_support.dart';
import 'support/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  Future<Uint8List> pixels(WidgetTester t) async {
    final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('lava-atmosphere')).first,
    );
    return (await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = (await image.toByteData())!.buffer.asUint8List();
      image.dispose();
      return bytes;
    }))!;
  }

  testWidgets('glow moves while content stays still, and pauses offscreen', (
    t,
  ) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpPair(
      t,
      BaselineExplore(trackingStart: DateTime(2026, 11, 30)),
      brightness: Brightness.light,
      size: const Size(390, 844),
      settle: false,
      animateBackground: true,
    );
    final position = t.getTopLeft(find.text('All your signals'));
    final start = await pixels(t);
    await t.pump(const Duration(seconds: 2));
    expect(await pixels(t), isNot(orderedEquals(start)));
    expect(t.getTopLeft(find.text('All your signals')), position);
    await expectLater(
      find.byType(BaselineExplore),
      matchesGoldenFile('goldens/baseline_explore_motion_middle.png'),
    );
    await t.pump(const Duration(seconds: 2));
    await expectLater(
      find.byType(BaselineExplore),
      matchesGoldenFile('goldens/baseline_explore_motion_low.png'),
    );

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    final paused = await pixels(t);
    await t.pump(const Duration(seconds: 6));
    expect(await pixels(t), orderedEquals(paused));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    await t.pump(const Duration(seconds: 6));
    expect(await pixels(t), isNot(orderedEquals(paused)));

    // An opaque destination disables the previous route's TickerMode.
    final context = t.element(find.byType(BaselineExplore));
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Detail'))),
    );
    await t.pumpAndSettle();
    expect(t.hasRunningAnimations, false);
    Navigator.of(t.element(find.text('Detail'))).pop();
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(t.hasRunningAnimations, true);
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
  });

  testWidgets('Reduce Motion keeps a stationary glow', (t) async {
    await pumpPair(
      t,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: BaselineExplore(trackingStart: DateTime(2026, 11, 30)),
        ),
      ),
      brightness: Brightness.light,
      size: const Size(320, 700),
      animateBackground: true,
    );
    final start = await pixels(t);
    await t.pump(const Duration(seconds: 6));
    expect(await pixels(t), orderedEquals(start));
    expect(t.hasRunningAnimations, false);
    expect(t.takeException(), isNull);
  });
}
