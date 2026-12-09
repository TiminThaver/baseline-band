import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/band_object.dart';

void main() {
  testWidgets(
    'the decorative band is removed while collection runs in the background',
    (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 220,
              height: 220,
              child: BaselineBandObject(),
            ),
          ),
        ),
      );
      expect(find.byType(Image), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.byType(UiKitView), findsNothing);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
