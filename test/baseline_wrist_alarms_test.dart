import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:openstrap_edge/state/remote_wrist_alarms.dart';
import 'package:openstrap_edge/state/alarm_schedule.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async { SharedPreferences.setMockInitialValues({}); await RemoteWristAlarmStore.clear(); });
  final now = DateTime.utc(2026, 12, 6, 12);
  Map<String, dynamic> snapshot(int revision, {int ack = -1}) => {
    'band_id': 'band-a', 'revision': revision, 'cancel_ack_revision': ack,
    'alarms': [{'id':'one', 'fire_at':'2026-12-07T07:00:00-05:00'}],
  };
  test('remote times use absolute offsets, reject missing offsets/past values and deduplicate', () {
    final rows = [
      {'id':'a','fire_at':'2026-12-07T07:00:00-05:00'},
      {'id':'b','fire_at':'2026-12-07T12:00:00Z'},
      {'id':'bad','fire_at':'2026-12-07T07:00:00'},
      {'id':'past','fire_at':'2020-01-01T07:00:00Z'},
    ];
    expect(remoteWristOccurrences(rows, now: now), [DateTime.utc(2026,12,7,12)]);
  });
  test('remote and weekly alarms share one earliest slot and weekly schedule survives', () {
    final schedule = [const AlarmScheduleEntry(weekday:0,hour:7,minute:0)];
    final localNow = DateTime(2026,12,6,12);
    final remote = DateTime(2026,12,6,18);
    expect(nextCombinedAlarmOccurrence(schedule,[remote],localNow),remote);
    expect(nextCombinedAlarmOccurrence(schedule,[remote],remote),DateTime(2026,12,7,7));
    expect(schedule.single.enabled,true);
    expect(nextCombinedAlarmOccurrence([],[],now),isNull);
  });
  test('cached alarms are band bound and older snapshots cannot overwrite newer commands', () async {
    await RemoteWristAlarmStore.accept(snapshot(2),'band-a');
    await RemoteWristAlarmStore.accept(snapshot(1),'band-a');
    expect((await RemoteWristAlarmStore.read())['revision'],2);
    expect(await RemoteWristAlarmStore.upcoming('band-b',now:now),isEmpty);
    expect(await RemoteWristAlarmStore.upcoming('band-a',now:now),hasLength(1));
    final epoch=DateTime.parse('2026-12-07T07:00:00-05:00').millisecondsSinceEpoch ~/ 1000;
    expect(await RemoteWristAlarmStore.ownsEpoch('band-a',epoch),true);
    expect(await RemoteWristAlarmStore.ownsEpoch('band-b',epoch),false);
    await expectLater(RemoteWristAlarmStore.accept(snapshot(3),'band-b'),throwsStateError);
  });
  test('cancel barrier survives in-flight fetch until server acknowledges it', () async {
    await RemoteWristAlarmStore.accept(snapshot(2),'band-a');
    await RemoteWristAlarmStore.cancelLocally('band-a');
    await RemoteWristAlarmStore.accept(snapshot(3),'band-a');
    expect(await RemoteWristAlarmStore.upcoming('band-a',now:now),isEmpty);
    await RemoteWristAlarmStore.accept(snapshot(4,ack:2),'band-a');
    expect(await RemoteWristAlarmStore.upcoming('band-a',now:now),hasLength(1));
  });
  test('pending slot restoration survives a snapshot and clears only after reconciliation', () async {
    await RemoteWristAlarmStore.accept(snapshot(1),'band-a');
    await RemoteWristAlarmStore.markNeedsRearm('band-a');
    await RemoteWristAlarmStore.accept(snapshot(2),'band-a');
    expect((await RemoteWristAlarmStore.read())['needs_rearm'],true);
    await RemoteWristAlarmStore.markRearmed('band-a');
    expect((await RemoteWristAlarmStore.read())['needs_rearm'],false);
  });
  test('stop survives fetch without removing future alarms; a fired slot cannot re-arm on a fast band clock', () async {
    await RemoteWristAlarmStore.accept(snapshot(1),'band-a');
    await Future.wait([
      RemoteWristAlarmStore.markStop('band-a','stop-one','accepted_by_band'),
      RemoteWristAlarmStore.markFired('band-a',DateTime.parse('2026-12-07T07:00:00-05:00').millisecondsSinceEpoch ~/ 1000,now),
      RemoteWristAlarmStore.accept(snapshot(2),'band-a'),
    ]);
    final state=await RemoteWristAlarmStore.read();
    expect(state['last_stop_id'],'stop-one');
    expect(state['fired_epoch'],DateTime.parse('2026-12-07T07:00:00-05:00').millisecondsSinceEpoch ~/ 1000);
    expect(await RemoteWristAlarmStore.upcoming('band-a',now:now),isEmpty);
    await RemoteWristAlarmStore.clear();expect(await RemoteWristAlarmStore.read(),isEmpty);
  });
}
