import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:openstrap_edge/baseline/legal.dart';
import 'package:openstrap_edge/baseline/sync.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'support/bundled_fonts.dart';
import 'support/pair_ui_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  test(
    'standalone ignores tracker state, persists its start, and sends no requests',
    () async {
      SharedPreferences.setMockInitialValues({});
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final path = p.join(await getDatabasesPath(), 'baseline_outbox.db');
      await databaseFactory.deleteDatabase(path);
      FlutterSecureStorage.setMockInitialValues({
        'baseline_collector_token': 'owner-token',
      });
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{}', 500);
      });
      final sync = BaselineSync(standalone: true, client: client);
      await sync.initialize();
      final store = await openDatabase(path);
      for (final entry in {
        'last_upload': '2026-11-30',
        'expires_at': '2099-01-01',
        'chat_url': 'https://example.com/private',
      }.entries) {
        await store.insert('settings', {
          'key': entry.key,
          'value': entry.value,
        });
      }
      await store.insert('batches', {'id': 'private-batch', 'body': '{}'});
      sync.dispose();
      final reopened = BaselineSync(standalone: true, client: client);
      await reopened.initialize();
      expect(dayLabelOf(reopened.trackingStart), todayLabel());
      expect(reopened.connected, false);
      expect(reopened.lastUpload, isNull);
      expect(reopened.chatUrl, isNull);
      expect(reopened.expiresAt, isNull);
      expect(reopened.queued, 0);
      await reopened.sync();
      await expectLater(reopened.connect('password'), throwsStateError);
      await expectLater(reopened.exchangeWristAlarms({}), throwsStateError);
      await reopened.disconnect();
      await reopened.clearForReset();
      expect(calls, 0);
      expect(
        await reopened.secure.read(key: 'baseline_collector_token'),
        'owner-token',
      );
      expect(await store.query('batches'), isEmpty);
      expect(
        (await store.query(
          'settings',
          where: 'key = ?',
          whereArgs: ['tracking_start'],
        )).single['value'],
        todayLabel(),
      );
      reopened.dispose();
      client.close();
      await store.close();
      await databaseFactory.deleteDatabase(path);
    },
  );

  testWidgets(
    'standalone overview and history offer local actions without tracker controls',
    (t) async {
      var syncs = 0;
      await pumpPair(
        t,
        BaselineView(
          standalone: true,
          data: BaselineViewData(
            bandStatus: 'Not connected',
            trackingStart: DateTime(2026, 12, 7),
          ),
          onConnect: () => fail('Tracker connect must be absent'),
          onSync: () => syncs++,
          onSettings: () {},
          onTracker: () => fail('Private tracker must be absent'),
          onChat: () {},
        ),
        brightness: Brightness.light,
        size: const Size(390, 844),
      );
      expect(find.text('Your band'), findsOneWidget);
      await t.tap(find.byTooltip('Sync band'));
      expect(syncs, 1);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -1800));
      await t.pumpAndSettle();
      expect(find.text('Connect Baseline'), findsNothing);
      expect(find.text('Open my tracker'), findsNothing);
      await t.tap(find.text('History'));
      await t.pumpAndSettle();
      expect(find.text('Band data'), findsOneWidget);
      expect(find.text('Last confirmed by Baseline'), findsNothing);
      expect(find.text('Open my tracker'), findsNothing);
      expect(find.byTooltip('Pause background motion'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('standalone privacy notice is available offline', (t) async {
    await pumpPair(
      t,
      const BaselineLegalScreen(),
      brightness: Brightness.light,
    );
    await t.tap(find.text('Standalone privacy notice'));
    await t.pumpAndSettle();
    await t.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.textContaining('modified OpenStrap Edge build'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
