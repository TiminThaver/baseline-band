import 'dart:convert';
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:openstrap_edge/baseline/sync.dart';
import 'package:openstrap_edge/baseline/metric_history.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/sync/reset_gate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  test(
    'a failed upload survives reopening the queue, retries exactly, and completes only after its receipt',
    () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      LocalDb.dbName = 'baseline_upload_source_test.db';
      final root = await getDatabasesPath();
      await databaseFactory.deleteDatabase(p.join(root, LocalDb.dbName));
      await databaseFactory.deleteDatabase(p.join(root, 'baseline_outbox.db'));
      FlutterSecureStorage.setMockInitialValues({
        'baseline_collector_token': 'test-scoped-token',
      });
      final db = await LocalDb.instance;
      final at =
          DateTime.now()
              .subtract(const Duration(minutes: 5))
              .millisecondsSinceEpoch ~/
          1000;
      final minute = at ~/ 60 * 60;
      for (final ts in [
        DateTime(2026, 11, 20).millisecondsSinceEpoch ~/ 1000,
        minute,
      ]) {
        await db.insert('decoded_onehz', {
          'device_id': '',
          'ts_ms': ts * 1000,
          'rec_ts': ts,
          'counter': ts,
          'hr': 61,
        });
      }
      // WHOOP tiles work before Baseline is connected and cannot show an old night as today.
      await db.insert('metric_series', {
        'date': '2026-11-20',
        'key': 'rmssd',
        'value': 88,
      });
      await db.insert('metric_series_version', {
        'date': '2026-11-20',
        'source': 'band',
        'algo_version': 1,
      });
      FlutterSecureStorage.setMockInitialValues({});
      final unlinked = BaselineSync();
      await unlinked.initialize();
      unlinked.trackingStart = DateTime.parse(dayLabelBefore(todayLabel(), 2)!);
      await unlinked.refreshReadings(force: true);
      expect(unlinked.connected, false);
      expect(unlinked.dailyValues, isEmpty);
      await db.insert('metric_series', {
        'date': todayLabel(),
        'key': 'rmssd',
        'value': 44,
      });
      await db.insert('metric_series_version', {
        'date': todayLabel(),
        'source': 'band',
        'algo_version': 1,
      });
      final yesterday = dayLabelBefore(todayLabel(), 1)!;
      await db.insert('metric_series', {
        'date': yesterday,
        'key': 'tst_min',
        'value': 280,
      });
      await db.insert('metric_series_version', {
        'date': yesterday,
        'source': 'band',
        'algo_version': 1,
      });
      await unlinked.refreshReadings(force: true);
      expect(unlinked.currentDailyValues, {'hrv_rmssd': 44.0});
      expect(unlinked.readingsLoaded, true);
      expect(unlinked.historyDays.map((day) => day.date), [
        yesterday,
        todayLabel(),
      ]);
      expect(unlinked.historyDays.first.signals['sleep_duration'], 280);
      expect(
        unlinked.currentDailyValues['sleep_duration'],
        isNull,
        reason: 'Yesterday’s sleep is never filled into today',
      );
      unlinked.dailyDate = '2026-11-20';
      expect(
        unlinked.currentDailyValues,
        isEmpty,
        reason: 'A cached prior-day tile cannot be shown as today',
      );
      expect(unlinked.latestStored?.millisecondsSinceEpoch, minute * 1000);
      // Remove this UI-only fixture so the retry assertions below remain one HR sample.
      await db.delete(
        'metric_series',
        where: 'date = ?',
        whereArgs: [todayLabel()],
      );
      await db.delete(
        'metric_series_version',
        where: 'date = ?',
        whereArgs: [todayLabel()],
      );
      await db.delete(
        'metric_series',
        where: 'date = ?',
        whereArgs: [yesterday],
      );
      await db.delete(
        'metric_series_version',
        where: 'date = ?',
        whereArgs: [yesterday],
      );
      unlinked.dispose();
      FlutterSecureStorage.setMockInitialValues({
        'baseline_collector_token': 'test-scoped-token',
      });
      String? attempted;
      var calls = 0;
      final failed = BaselineSync(
        client: MockClient((req) async {
          calls++;
          attempted = req.body;
          return http.Response('{}', 503);
        }),
      );
      await failed.initialize();
      await failed.sync();
      expect(calls, 1);
      expect(failed.queued, 1);
      expect(failed.lastUpload, isNull);
      expect(failed.busy, false);
      final data = jsonDecode(attempted!) as Map;
      expect(data['samples'], hasLength(1));
      expect(
        data['samples'][0]['sampled_at'],
        DateTime.fromMillisecondsSinceEpoch(
          minute * 1000,
          isUtc: true,
        ).toIso8601String(),
      );
      final queue = await openDatabase(p.join(root, 'baseline_outbox.db'));
      await queue.close();
      failed.dispose();
      final resumed = BaselineSync(
        client: MockClient((req) async {
          calls++;
          if (calls == 2) expect(req.body, attempted);
          final batch = jsonDecode(req.body) as Map;
          return http.Response(
            jsonEncode({
              'receipt': {'batch_id': batch['batch_id'], 'duplicate': true},
            }),
            200,
          );
        }),
      );
      await resumed.initialize();
      expect(resumed.queued, 1);
      await resumed.sync();
      expect(resumed.queued, 0);
      expect(resumed.lastUpload, isNotNull);
      await resumed.sync();
      expect(
        calls,
        2,
        reason: 'Unchanged acknowledged batches must not be sent again',
      );
      final pendingQueue = await openDatabase(
        p.join(root, 'baseline_outbox.db'),
      );
      for (final id in ['budget-one', 'budget-two']) {
        await pendingQueue.insert('batches', {
          'id': id,
          'body': jsonEncode({'batch_id': id}),
        });
      }
      await resumed.sync(timeBudget: Duration.zero);
      expect(
        calls,
        2,
        reason: 'An expired OS upload budget starts no requests',
      );
      expect(resumed.queued, 2);
      await resumed.sync(maxBatches: 1);
      expect(calls, 3);
      expect(
        resumed.queued,
        1,
        reason: 'A bounded background pass retains the remaining queue',
      );
      await resumed.sync(maxBatches: 1);
      expect(calls, 4);
      expect(resumed.queued, 0);
      final oldDevice = resumed.deviceId;
      final dispatched = Completer<void>();
      final receipt = Completer<http.Response>();
      await pendingQueue.insert('batches', {
        'id': 'reset-race',
        'body': jsonEncode({'batch_id': 'reset-race'}),
      });
      final racing = BaselineSync(
        client: MockClient((req) async {
          dispatched.complete();
          return receipt.future;
        }),
      );
      await racing.initialize();
      racing.historyDays = [
        BaselineMetricDay(date: todayLabel(), signals: const {'hrv_rmssd': 44}),
      ];
      racing.readingsLoaded = true;
      final sending = racing.sync();
      await dispatched.future;
      ResetGate.enter();
      try {
        final resetting = racing.clearForReset();
        receipt.complete(
          http.Response(
            jsonEncode({
              'receipt': {'batch_id': 'reset-race'},
            }),
            200,
          ),
        );
        await sending;
        await resetting;
        expect(
          racing.lastUpload,
          isNull,
          reason: 'A pre-reset receipt cannot restore state',
        );
        expect(racing.connected, false);
        expect(racing.queued, 0);
        expect(racing.historyDays, isEmpty);
        expect(racing.readingsLoaded, false);
        expect(racing.deviceId, isNot(oldDevice));
        expect(await pendingQueue.query('batches'), isEmpty);
        expect(
          await racing.secure.read(key: 'baseline_collector_token'),
          isNull,
        );
      } finally {
        ResetGate.leave();
        racing.dispose();
      }
      resumed.dispose();
      await (await openDatabase(p.join(root, 'baseline_outbox.db'))).close();
      await LocalDb.close();
      await databaseFactory.deleteDatabase(p.join(root, LocalDb.dbName));
      await databaseFactory.deleteDatabase(p.join(root, 'baseline_outbox.db'));
    },
  );
}
