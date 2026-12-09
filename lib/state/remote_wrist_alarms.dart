import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Durable remote occurrences feed the existing single-slot scheduler. Local
/// cancellation is a revision barrier, so an in-flight fetch cannot re-arm it.
class RemoteWristAlarmStore {
  static const key = 'baseline_wrist_alarm_state_v1';
  static Future<void> _tail = Future<void>.value();
  static Future<void> _change(
    Future<Map<String, dynamic>?> Function(Map<String, dynamic>) change,
  ) {
    final next = _tail.then((_) async {
      final state = await change(await read());
      if (state == null) return;
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(key, jsonEncode(state))) {
        throw StateError('Wrist alarm state could not be saved');
      }
    });
    _tail = next.catchError((Object _) {});
    return next;
  }

  static Future<Map<String, dynamic>> read() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    try {
      final raw = jsonDecode(p.getString(key) ?? '{}');
      return raw is Map ? Map<String, dynamic>.from(raw) : {};
    } catch (_) {
      return {};
    }
  }

  static Future<void> accept(Map<String, dynamic> snapshot, String bandId) =>
      _change((old) async {
        if (snapshot['band_id'] != bandId ||
            snapshot['revision'] is! int ||
            snapshot['alarms'] is! List) {
          throw StateError('The alarm snapshot does not match this band');
        }
        final sameBand = old['band_id'] == bandId;
        if (sameBand &&
            (old['revision'] as int? ?? -1) > (snapshot['revision'] as int)) {
          return null;
        }
        final barrier = sameBand ? old['cancel_before_revision'] as int? : null;
        final acknowledged = snapshot['cancel_ack_revision'] as int? ?? -1;
        return {
          ...snapshot,
          if (sameBand) ...{
            'last_stop_id': old['last_stop_id'],
            'last_stop_status': old['last_stop_status'],
            'fired_epoch': old['fired_epoch'],
            'fired_at': old['fired_at'],
            'needs_rearm': old['needs_rearm'],
          },
          if (barrier != null && acknowledged < barrier)
            'cancel_before_revision': barrier,
        };
      });
  static Future<bool> ownsEpoch(String? bandId, int epoch) async {
    final state = await read();
    if (bandId == null ||
        state['band_id'] != bandId ||
        state['alarms'] is! List) {
      return false;
    }
    return (state['alarms'] as List).any(
      (row) =>
          row is Map &&
          row['fire_at'] is String &&
          DateTime.tryParse(row['fire_at'] as String)?.millisecondsSinceEpoch ==
              epoch * 1000,
    );
  }

  static Future<List<DateTime>> upcoming(
    String? bandId, {
    DateTime? now,
  }) async {
    await _tail;
    final state = await read();
    if (bandId == null ||
        state['band_id'] != bandId ||
        state['cancel_before_revision'] != null) {
      return [];
    }
    return remoteWristOccurrences(state['alarms'], now: now ?? DateTime.now())
        .where(
          (at) => at.millisecondsSinceEpoch ~/ 1000 != state['fired_epoch'],
        )
        .toList();
  }

  static Future<void> markStop(
    String bandId,
    String id,
    String status, {
    bool needsRearm = false,
  }) => _change(
    (state) async => state['band_id'] != bandId
        ? null
        : {
            ...state,
            'last_stop_id': id,
            'last_stop_status': status,
            if (needsRearm) 'needs_rearm': true,
          },
  );
  static Future<void> markNeedsRearm(String bandId) => _change(
    (state) async =>
        state['band_id'] != bandId ? null : {...state, 'needs_rearm': true},
  );

  static Future<void> markRearmed(String bandId) => _change(
    (state) async =>
        state['band_id'] != bandId ? null : {...state, 'needs_rearm': false},
  );

  static Future<void> markFired(String? bandId, int? epoch, DateTime firedAt) =>
      _change(
        (state) async => state['band_id'] != bandId || epoch == null
            ? null
            : {
                ...state,
                'fired_epoch': epoch,
                'fired_at': firedAt.toUtc().toIso8601String(),
              },
      );
  static Future<void> cancelLocally(String? bandId) => _change(
    (state) async => state['band_id'] != bandId
        ? null
        : {
            ...state,
            'alarms': [],
            'cancel_before_revision': state['revision'] ?? 0,
          },
  );
  static Future<void> clear() async {
    await _tail;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}

List<DateTime> remoteWristOccurrences(Object? rows, {required DateTime now}) {
  if (rows is! List) return [];
  final seen = <int, DateTime>{};
  for (final row in rows) {
    if (row is! Map || row['id'] is! String || row['fire_at'] is! String) {
      continue;
    }
    final text = row['fire_at'] as String;
    if (!RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(text)) continue;
    final at = DateTime.tryParse(text);
    if (at == null || !at.isAfter(now)) continue;
    seen[at.millisecondsSinceEpoch] = at;
  }
  return seen.values.toList()..sort();
}
