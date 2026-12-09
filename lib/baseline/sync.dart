// Personal Baseline integration, November 30, 2026. Uploads are opt-in and
// independent of the band's commit-before-ACK path; networking never blocks BLE.
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../data/db.dart';
import '../data/day_label.dart';
import '../sync/reset_gate.dart';
import '../state/remote_wrist_alarms.dart';
import 'payload.dart';
import 'metric_history.dart';
import 'sleep_blocks.dart';
import 'daily_readings.dart';
import 'sleep_breathing_summary.dart';
import 'build.dart';
export 'build.dart';

DateTime _localTrackingStart() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

class BaselineSync extends ChangeNotifier {
  static final instance = BaselineSync();
  final http.Client client;
  final FlutterSecureStorage secure;
  final bool standalone;
  BaselineSync({
    http.Client? client,
    FlutterSecureStorage? secure,
    this.standalone = baselineStandaloneBuild,
  }) : trackingStart = standalone
           ? _localTrackingStart()
           : DateTime(2026, 11, 30),
       client = client ?? http.Client(),
       secure =
           secure ??
           const FlutterSecureStorage(
             iOptions: IOSOptions(
               accessibility: KeychainAccessibility.first_unlock_this_device,
             ),
           );

  Future<void>? _initializing;
  Database? _db;
  String? _token;
  String deviceId = '';
  String? expiresAt;
  DateTime trackingStart;
  DateTime? lastUpload;
  DateTime? latestStored;
  DateTime? oldestStored;
  String? chatUrl;
  String? error;
  String? readingsError;
  Map<String, num> dailyValues = {};
  Map<String, String> dailyAbsenceSummaries = {};
  BaselineSleepBreathingEstimate? _sleepBreathingEstimate;
  BaselineSleepBreathingEstimate? get currentSleepBreathingEstimate =>
      dailyDate == todayLabel() ? _sleepBreathingEstimate : null;
  List<BaselineMetricDay> historyDays = const [];
  List<BaselineSleepBlock> _sleepBlocks = const [];
  List<BaselineSleepBlock> get currentSleepBlocks =>
      dailyDate == todayLabel() ? _sleepBlocks : const [];
  bool readingsLoaded = false;
  String? dailyDate;
  Map<String, num> get currentDailyValues =>
      dailyDate == todayLabel() ? dailyValues : const {};
  Map<String, String> get currentDailyAbsenceSummaries =>
      dailyDate == todayLabel() ? dailyAbsenceSummaries : const {};
  DateTime? _lastReadingsRefresh;
  bool _reading = false;
  int queued = 0;
  bool busy = false;
  bool _resetting = false;
  Completer<void>? _operationDone;
  bool ready = false;
  bool get connected => !standalone && _token != null;
  Timer? _scheduled;

  Future<void> initialize() {
    final pending = _initializing ??= _init();
    return pending.catchError((Object error, StackTrace stack) {
      _initializing = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<void> _init() async {
    _db = await openDatabase(
      p.join(await getDatabasesPath(), 'baseline_outbox.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE batches (id TEXT PRIMARY KEY, body TEXT, delivered_at TEXT)',
        );
      },
    );
    deviceId =
        await _get('device_id') ?? 'baseline-iphone-${const Uuid().v4()}';
    await _set('device_id', deviceId);
    _token = standalone
        ? null
        : await secure.read(key: 'baseline_collector_token');
    expiresAt = standalone ? null : await _get('expires_at');
    chatUrl = standalone ? null : await _get('chat_url');
    trackingStart =
        DateTime.tryParse(await _get('tracking_start') ?? '') ?? trackingStart;
    if (standalone) await _set('tracking_start', dayLabelOf(trackingStart));
    lastUpload = standalone
        ? null
        : DateTime.tryParse(await _get('last_upload') ?? '');
    await _count();
    ready = true;
    notifyListeners();
  }

  Future<String?> _get(String key) async {
    final rows = await _db!.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> _set(String key, String value) => _db!
      .insert('settings', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace)
      .then((_) {});
  Future<void> _count() async {
    if (standalone) {
      queued = 0;
      return;
    }
    queued =
        Sqflite.firstIntValue(
          await _db!.rawQuery(
            'SELECT COUNT(*) FROM batches WHERE delivered_at IS NULL',
          ),
        ) ??
        0;
  }

  /// A pending timer is not restarted by the 1-Hz UI notifications, so a stream
  /// cannot indefinitely postpone uploads. iOS suspension still controls runtime.
  void schedule() {
    unawaited(refreshReadings());
    if (standalone) return;
    if (_resetting ||
        ResetGate.active ||
        !connected ||
        _scheduled != null ||
        busy) {
      return;
    }
    _scheduled = Timer(const Duration(seconds: 12), () {
      _scheduled = null;
      unawaited(sync());
    });
  }

  /// Read today's saved measurements independently of tracker authentication.
  /// The exact day and band provenance prevent an old scored night appearing today.
  Future<void> refreshReadings({bool force = false}) async {
    final generation = ResetGate.generation;
    if (_resetting ||
        ResetGate.active ||
        _reading ||
        (!force &&
            _lastReadingsRefresh != null &&
            DateTime.now().difference(_lastReadingsRefresh!) <
                const Duration(seconds: 30))) {
      return;
    }
    _reading = true;
    _lastReadingsRefresh = DateTime.now();
    try {
      final date = todayLabel();
      final window = dayLabelBefore(date, 29)!;
      final firstWear = dayLabelOf(trackingStart);
      final since = window.compareTo(firstWear) < 0 ? firstWear : window;
      final snapshot = await LocalDb.withReadExecutor((db) async {
        final today = await loadBaselineDailyRows(
          executor: db,
          since: since,
          until: date,
        );
        final range = await db.rawQuery(
          "SELECT MIN(rec_ts) AS oldest, MAX(rec_ts) AS latest FROM decoded_onehz WHERE device_id = '' AND $kPrimaryBandSourceSql",
        );
        final blocks = await loadBaselineSleepBlocks(
          date,
          firstDay: firstWear,
          executor: db,
        );
        final sleepBreathing = await loadBaselineSleepBreathingEstimate(
          date,
          trackingStart: trackingStart,
          executor: db,
        );
        return (today, range.first, blocks, sleepBreathing);
      });
      if (_resetting || ResetGate.changedSince(generation)) return;
      dailyDate = date;
      historyDays = baselineMetricDays(snapshot.$1, since, date);
      _sleepBlocks = snapshot.$3;
      _sleepBreathingEstimate = snapshot.$4;
      readingsLoaded = true;
      dailyValues = {
        for (final sample in baselineDailySamples(
          snapshot.$1.where((row) => row['date'] == date),
          dayLabelOf(trackingStart),
          date,
        ))
          sample['metric'] as String: sample['value'] as num,
      };
      final todayRows = snapshot.$1.where(
        (row) => row['date'] == date && row['source'] == 'band',
      );
      dailyAbsenceSummaries = todayRows.isEmpty
          ? {}
          : baselineDailyAbsenceSummaries(todayRows.first);
      DateTime? instant(Object? v) => v is num && v > 0
          ? DateTime.fromMillisecondsSinceEpoch(v.toInt() * 1000)
          : null;
      oldestStored = instant(snapshot.$2['oldest']);
      latestStored = instant(snapshot.$2['latest']);
      readingsError = null;
    } catch (_) {
      readingsError = 'Saved measurements could not be loaded. Try again.';
    } finally {
      _reading = false;
      notifyListeners();
    }
  }

  Future<void> connect(String password) async {
    if (standalone) {
      throw StateError(
        'This standalone build does not connect to a Baseline tracker.',
      );
    }
    await initialize();
    if (busy || _resetting || ResetGate.active) return;
    final generation = ResetGate.generation;
    _operationDone = Completer<void>();
    busy = true;
    error = null;
    notifyListeners();
    try {
      final login = await client
          .post(
            Uri.parse('$baselineOrigin/api/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'password': password}),
          )
          .timeout(const Duration(seconds: 15));
      if (login.statusCode != 200) {
        throw StateError(
          'Baseline sign-in failed. Check the tracker password.',
        );
      }
      if (ResetGate.changedSince(generation)) return;
      final loginToken = (jsonDecode(login.body) as Map)['token'] as String;
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $loginToken',
      };
      final response = await client
          .post(
            Uri.parse('$baselineOrigin/api/collector'),
            headers: headers,
            body: jsonEncode({'device_id': deviceId}),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw StateError(
          'The Baseline connection could not be created (${response.statusCode}).',
        );
      }
      if (ResetGate.changedSince(generation)) return;
      final data = jsonDecode(response.body) as Map;
      final token = data['token'] as String;
      await secure.write(key: 'baseline_collector_token', value: token);
      await _set('expires_at', data['expires_at'] as String);
      await _set('tracking_start', trackingStart.toIso8601String());
      _token = token;
      expiresAt = data['expires_at'] as String;
      // The ordinary login is short-lived and never persisted. Only the saved
      // conversation destination is retained; dose and meal records are not.
      try {
        final logs = await client
            .get(Uri.parse('$baselineOrigin/api/logs'), headers: headers)
            .timeout(const Duration(seconds: 10));
        if (logs.statusCode == 200) {
          final raw =
              (jsonDecode(logs.body)
                  as Map)['profile']?['chatGptConversationUrl'];
          final uri = raw is String ? Uri.tryParse(raw) : null;
          if (uri?.scheme == 'https' &&
              uri?.host == 'chatgpt.com' &&
              uri!.path.startsWith('/c/')) {
            chatUrl = uri.replace(query: '', fragment: '').toString();
            await _set('chat_url', chatUrl!);
          }
        }
      } catch (_) {
        /* The tracker can still receive readings without a chat bookmark. */
      }
    } catch (e) {
      error = e is StateError
          ? e.message.toString()
          : 'Could not reach Baseline. Your band data remains on this phone.';
    } finally {
      _finishOperation();
    }
    if (connected && !_resetting) await sync();
  }

  /// The upload credential can only exchange this phone's wrist commands.
  /// This endpoint cannot create alarms or read tracker records.
  Future<Map<String, dynamic>> exchangeWristAlarms(
    Map<String, dynamic> payload,
  ) async {
    if (standalone || _resetting || ResetGate.active || _token == null) {
      throw StateError('Connect Baseline to receive wrist commands.');
    }
    final response = await client
        .post(
          Uri.parse('$baselineOrigin/api/collector?view=wrist-alarms'),
          headers: {
            'Authorization': 'Bearer $_token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) {
      throw StateError('Wrist commands could not synchronize.');
    }
    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }

  Future<void> disconnect() async {
    if (standalone) return;
    if (busy) return;
    _scheduled?.cancel();
    _scheduled = null;
    await secure.delete(key: 'baseline_collector_token');
    _token = null;
    error = null;
    notifyListeners();
  }

  Future<void> sync({
    int maxBatches = 12,
    Duration timeBudget = const Duration(seconds: 30),
  }) async {
    if (standalone) return;
    final elapsed = Stopwatch()..start();
    try {
      await initialize();
    } catch (_) {
      error =
          'The upload queue could not be opened. No band records were changed.';
      notifyListeners();
      return;
    }
    if (busy || !connected || _resetting || ResetGate.active) return;
    final generation = ResetGate.generation;
    _operationDone = Completer<void>();
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _enqueue(generation);
      if (ResetGate.changedSince(generation)) return;
      final pending = await _db!.query(
        'batches',
        where: 'delivered_at IS NULL',
        orderBy: 'rowid',
        limit: maxBatches,
      );
      for (final row in pending) {
        if (ResetGate.changedSince(generation)) break;
        final remaining = timeBudget - elapsed.elapsed;
        if (remaining <= Duration.zero) break;
        final requestTimeout = remaining < const Duration(seconds: 12)
            ? remaining
            : const Duration(seconds: 12);
        final response = await client
            .post(
              Uri.parse('$baselineOrigin/api/biometrics'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $_token',
              },
              body: row['body'] as String,
            )
            .timeout(requestTimeout);
        if (ResetGate.changedSince(generation)) break;
        if (response.statusCode == 401) {
          await secure.delete(key: 'baseline_collector_token');
          _token = null;
          throw StateError(
            'Sign in again to reconnect Baseline. Queued readings are safe.',
          );
        }
        if (response.statusCode != 200 && response.statusCode != 202) {
          throw StateError(
            'Baseline returned ${response.statusCode}. Readings are queued for retry.',
          );
        }
        final receipt = (jsonDecode(response.body) as Map)['receipt'];
        if (receipt is! Map || receipt['batch_id'] != row['id']) {
          throw StateError(
            'Upload acknowledgement was incomplete. Readings are queued for retry.',
          );
        }
        lastUpload = DateTime.now();
        await _db!.transaction((txn) async {
          await txn.update(
            'batches',
            {
              'body': null,
              'delivered_at': lastUpload!.toUtc().toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [row['id']],
          );
          await txn.insert('settings', {
            'key': 'last_upload',
            'value': lastUpload!.toUtc().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        });
      }
    } catch (e) {
      error = e is StateError
          ? e.message.toString()
          : 'Upload paused. Readings stay queued and will retry automatically.';
    } finally {
      try {
        await _count();
      } catch (_) {
        error =
            'The local upload queue could not be read. No upload was marked complete.';
      } finally {
        _finishOperation();
      }
    }
  }

  void _finishOperation() {
    busy = false;
    final done = _operationDone;
    _operationDone = null;
    done?.complete();
    notifyListeners();
  }

  /// Called with ResetGate raised, before the original app wipes its ledger.
  /// Wait out an already dispatched request, then remove every local delivery
  /// artifact. A pre-reset receipt cannot recreate a last-upload timestamp.
  Future<void> clearForReset() async {
    _resetting = true;
    _scheduled?.cancel();
    _scheduled = null;
    _token = null;
    try {
      await initialize();
      await _operationDone?.future;
      if (!standalone) await secure.delete(key: 'baseline_collector_token');
      await RemoteWristAlarmStore.clear();
      _token = null;
      await _db!.transaction((txn) async {
        await txn.delete('batches');
        await txn.delete('settings');
      });
      deviceId = 'baseline-iphone-${const Uuid().v4()}';
      await _set('device_id', deviceId);
      expiresAt = chatUrl = error = readingsError = dailyDate = null;
      lastUpload = latestStored = oldestStored = null;
      dailyValues = {};
      dailyAbsenceSummaries = {};
      _sleepBreathingEstimate = null;
      historyDays = const [];
      _sleepBlocks = const [];
      readingsLoaded = false;
      queued = 0;
      if (standalone) {
        trackingStart = _localTrackingStart();
        await _set('tracking_start', dayLabelOf(trackingStart));
      }
      _lastReadingsRefresh = null;
    } finally {
      _token = null;
      _resetting = false;
      notifyListeners();
    }
  }

  Future<void> _enqueue(int generation) async {
    final now = DateTime.now();
    final sinceDay = dayLabelOf(trackingStart);
    final cursor =
        int.tryParse(await _get('hr_cursor') ?? '') ??
        trackingStart.millisecondsSinceEpoch ~/ 1000;
    final from = (cursor - 120).clamp(
      trackingStart.millisecondsSinceEpoch ~/ 1000,
      now.millisecondsSinceEpoch ~/ 1000,
    );
    final until = now.millisecondsSinceEpoch ~/ 1000 - 60;
    final snapshot = await LocalDb.withReadExecutor((db) async {
      final daily = await loadBaselineDailyRows(
        executor: db,
        since: sinceDay,
        until: todayLabel(now),
        now: now,
      );
      final heart = await db.rawQuery(
        '''SELECT CAST(rec_ts / 60 AS INTEGER) * 60 AS minute_ts,
        AVG(hr) AS bpm, COUNT(*) AS seconds FROM decoded_onehz
        WHERE device_id = '' AND $kPrimaryBandSourceSql AND rec_ts >= ? AND rec_ts <= ? AND hr BETWEEN 20 AND 260
        GROUP BY minute_ts ORDER BY minute_ts LIMIT 1000''',
        [from, until],
      );
      final range = await db.rawQuery(
        "SELECT MIN(rec_ts) AS oldest, MAX(rec_ts) AS latest FROM decoded_onehz WHERE device_id = '' AND $kPrimaryBandSourceSql",
      );
      return (daily, heart, range.first);
    });
    DateTime? instant(Object? value) => value is num && value > 0
        ? DateTime.fromMillisecondsSinceEpoch(value.toInt() * 1000)
        : null;
    oldestStored = instant(snapshot.$3['oldest']);
    latestStored = instant(snapshot.$3['latest']);
    final samples = [
      ...baselineDailySamples(snapshot.$1, sinceDay, todayLabel()),
      ...baselineHeartSamples(snapshot.$2, trackingStart, now),
    ];
    await _db!.transaction((txn) async {
      if (ResetGate.changedSince(generation)) return;
      for (var i = 0; i < samples.length; i += 250) {
        final batch = baselineBatch(
          deviceId,
          samples.sublist(i, (i + 250).clamp(0, samples.length)),
        );
        await txn.insert('batches', {
          'id': batch['batch_id'],
          'body': jsonEncode(batch),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      if (snapshot.$2.isNotEmpty) {
        final at = snapshot.$2.last['minute_ts'] as num;
        await txn.insert('settings', {
          'key': 'hr_cursor',
          'value': at.toInt().toString(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    await _count();
  }
}
