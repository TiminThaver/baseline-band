import 'package:flutter/foundation.dart';
import '../ble/ble_engine.dart';
import '../state/remote_wrist_alarms.dart';
import '../sync/reset_gate.dart';
import 'sync.dart';

/// Runs only when iOS grants the collector runtime. Hardware acknowledgement,
/// not a queued HTTP request, is what is reported back as accepted.
class BaselineWristAlarms {
  static bool _running = false;
  static DateTime? _lastPoll;
  static String? lastError;
  static Future<void> sync({
    required BleEngine engine,
    required String bandId,
    required Future<({int? epoch, bool confirmed, bool reconciled})> Function(
      bool reconcile,
      bool resetHardware,
    )
    arm,
    bool force = false,
    bool Function()? stillCurrent,
  }) async {
    if (_running ||
        ResetGate.active ||
        (!force &&
            _lastPoll != null &&
            DateTime.now().difference(_lastPoll!) <
                const Duration(seconds: 10))) {
      return;
    }
    _running = true;
    _lastPoll = DateTime.now();
    final generation = ResetGate.generation;
    try {
      final collector = BaselineSync.instance;
      await collector.initialize();
      if (!collector.connected) return;
      final old = await RemoteWristAlarmStore.read();
      final sameBand = old['band_id'] == bandId;
      final snapshot = await collector.exchangeWristAlarms({
        'band_id': bandId,
        'connected': engine.isConnected,
        if (sameBand && old['cancel_before_revision'] is int)
          'cancel_before_revision': old['cancel_before_revision'],
      });
      if (!collector.connected ||
          ResetGate.changedSince(generation) ||
          stillCurrent?.call() == false) {
        return;
      }
      if (snapshot['device_id'] != collector.deviceId) {
        throw StateError('Alarm collector identity mismatch');
      }
      await RemoteWristAlarmStore.accept(snapshot, bandId);
      var state = await RemoteWristAlarmStore.read();
      if (!collector.connected ||
          stillCurrent?.call() == false ||
          ResetGate.changedSince(generation)) {
        return;
      }
      final stop = snapshot['stop'];
      if (stop is Map &&
          stop['id'] is String &&
          stop['id'] != state['last_stop_id'] &&
          DateTime.tryParse(
                stop['expiresAt'] as String? ?? '',
              )?.isAfter(DateTime.now()) ==
              true &&
          engine.isConnected) {
        final stopped = await engine.stopWristAlarmAcknowledged(
          beforeAlarmCancel: () async {
            if (!collector.connected ||
                ResetGate.changedSince(generation) ||
                stillCurrent?.call() == false) {
              throw StateError('Wrist connection changed.');
            }
            await RemoteWristAlarmStore.markNeedsRearm(bandId);
            if (!collector.connected ||
                ResetGate.changedSince(generation) ||
                stillCurrent?.call() == false) {
              throw StateError('Wrist connection changed.');
            }
          },
        );
        if (!collector.connected ||
            ResetGate.changedSince(generation) ||
            stillCurrent?.call() == false) {
          return;
        }
        if (stopped.accepted || stopped.terminalFailure) {
          await RemoteWristAlarmStore.markStop(
            bandId,
            stop['id'] as String,
            stopped.accepted ? 'accepted_by_band' : 'failed',
            needsRearm: stopped.clearedAlarm,
          );
        }
      }
      if (!collector.connected ||
          !engine.isConnected ||
          stillCurrent?.call() == false) {
        return;
      }
      state = await RemoteWristAlarmStore.read();
      final resetHardware = state['needs_rearm'] == true;
      final reconcile =
          resetHardware ||
          (snapshot['alarms'] as List).isNotEmpty ||
          (sameBand &&
              old['alarms'] is List &&
              (old['alarms'] as List).isNotEmpty) ||
          (sameBand && old['cancel_before_revision'] != null);
      final armed = await arm(reconcile, resetHardware);
      if (resetHardware && armed.reconciled) {
        await RemoteWristAlarmStore.markRearmed(bandId);
      }
      if (!collector.connected ||
          ResetGate.changedSince(generation) ||
          stillCurrent?.call() == false) {
        return;
      }
      state = await RemoteWristAlarmStore.read();
      await collector.exchangeWristAlarms({
        'band_id': bandId,
        'connected': true,
        'receipt': {
          'revision': snapshot['revision'],
          'armedEpoch': armed.epoch,
          'confirmed': armed.confirmed,
          'stopId': state['last_stop_id'],
          'stopStatus': state['last_stop_status'],
          'firedEpoch': state['fired_epoch'],
          'firedAt': state['fired_at'],
        },
      });
      lastError = null;
    } catch (_) {
      lastError = 'Wrist commands are waiting for a phone and band connection.';
      debugPrint('[baseline-wrist] command delivery deferred');
    } finally {
      _running = false;
    }
  }
}
