import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_analytics/onehz.dart' as ana;
import 'package:openstrap_edge/compute/substrate.dart';

// Synthetic observations: a long, very quiet afternoon followed by a shorter
// accepted night. No user records or detector thresholds are embedded here.
Substrate _twoBlocks({bool overnight = true}) {
  final start = DateTime(2026, 4, 10, 12).millisecondsSinceEpoch ~/ 1000;
  final end = DateTime(2026, 4, 11, 9).millisecondsSinceEpoch ~/ 1000;
  final ts = <int>[], hr = <int>[];
  final ax = <double>[], ay = <double>[], az = <double>[];
  for (var t = start; t < end; t++) {
    final local = DateTime.fromMillisecondsSinceEpoch(t * 1000);
    final afternoon = local.day == 10 && local.hour >= 15 && local.hour < 22;
    final night =
        overnight && local.day == 11 && local.hour >= 2 && local.hour < 6;
    final asleep = afternoon || night;
    ts.add(t);
    hr.add(afternoon ? 40 : (night ? 52 : 82));
    final angle = (t % 9) * 10 * math.pi / 180;
    ax.add(asleep ? 0 : math.cos(angle));
    ay.add(0);
    az.add(asleep ? 1 : math.sin(angle));
  }
  final n = ts.length;
  return Substrate(
    tsSec: ts,
    hr: hr,
    rrTsMs: const [],
    rrMs: const [],
    ax: ax,
    ay: ay,
    az: az,
    spo2Red: List.filled(n, 0),
    spo2Ir: List.filled(n, 0),
    skinTemp: List.filled(n, 0),
    skinContact: List.filled(n, 0),
  );
}

void main() {
  test(
    'a longer yesterday candidate does not hide today\'s accepted night',
    () {
      final sub = _twoBlocks();
      // Prove the fixture exercises the selection bug: without day ownership,
      // the existing detector prefers yesterday, rather than finding no sleep.
      final unscoped = ana.segmentSleep(sub.accelSamples(), sub.hr1hz());
      expect(unscoped.present, isTrue);
      expect(
        DateTime.fromMillisecondsSinceEpoch(
          unscoped.window!.offsetMs!.toInt(),
        ).day,
        10,
      );

      final today = calendarDays(
        sub,
      ).singleWhere((d) => d.date == '2026-04-11');
      expect(today.sleep.present, isTrue);
      final wake = DateTime.fromMillisecondsSinceEpoch(
        today.sleep.window!.offsetMs!.toInt(),
      );
      expect(wake.day, 11);
      expect(wake.hour, inInclusiveRange(5, 6));
      expect(today.sleepSource, 'auto');
    },
  );

  test('yesterday alone never fills today with sleep', () {
    final today = calendarDays(
      _twoBlocks(overnight: false),
    ).singleWhere((d) => d.date == '2026-04-11');
    expect(today.sleep.present, isFalse);
    expect(today.sleepSource, 'none');
  });
}
