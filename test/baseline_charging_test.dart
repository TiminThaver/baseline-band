import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/view.dart';

void main() {
  testWidgets('charging taps once for a fresh connected transition only', (
    t,
  ) async {
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final event = DateTime.now();
    Future<void> show({
      bool connected = true,
      bool? charging,
      DateTime? at,
    }) async {
      await t.pumpWidget(
        MaterialApp(
          home: BaselineView(
            data: BaselineViewData(
              bandStatus: connected ? 'Connected' : 'Disconnected',
              trackingStart: DateTime(2026, 11, 30),
              battery: 68,
              charging: charging,
              bandConnected: connected,
              chargingEventAt: at,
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

    int taps() =>
        calls.where((c) => c.method == 'HapticFeedback.vibrate').length;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await show(charging: true, at: event);
    expect(taps(), 0); // Initial cache is never a start event.
    await show(charging: false);
    await show(charging: true, at: event);
    expect(taps(), 1);
    expect(find.text('Band charging · 68%'), findsOneWidget);
    expect(find.byKey(const ValueKey('band-charging-glow')), findsOneWidget);
    await show(charging: true, at: event);
    await show(charging: false);
    await show(charging: true, at: event);
    expect(taps(), 1); // Rebuild and event replay cannot buzz twice.
    await show(connected: false, charging: true, at: event);
    expect(find.text('Charging last reported · 68%'), findsOneWidget);
    expect(find.byKey(const ValueKey('band-charging-glow')), findsNothing);
    await show(charging: true, at: event);
    expect(taps(), 1); // Reconnection is not a fresh charging transition.
    await show(charging: false);
    await show(charging: true, at: event.subtract(const Duration(hours: 2)));
    expect(taps(), 1);
    await show(charging: false);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await show(charging: true, at: event.add(const Duration(seconds: 1)));
    expect(taps(), 1);
    expect(find.byKey(const ValueKey('band-charging-glow')), findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
  });
}
