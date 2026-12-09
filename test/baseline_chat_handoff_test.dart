// Platform-interface mocks exercise the installed share/launcher boundary.
// ignore_for_file: depend_on_referenced_packages
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart' show LinkDelegate;
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:openstrap_edge/baseline/chat_handoff.dart';
import 'package:openstrap_edge/baseline/lava_backdrop.dart';
import 'package:openstrap_edge/baseline/sleep_breathing_summary.dart';

class _Sharing extends SharePlatform {
  final texts = <String>[];
  final origins = <Rect?>[];
  ShareResult result = const ShareResult('', ShareResultStatus.dismissed);
  @override
  Future<ShareResult> share(
    String text, {
    String? subject,
    Rect? sharePositionOrigin,
  }) async {
    texts.add(text);
    origins.add(sharePositionOrigin);
    return result;
  }
}

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final opened = <String>[];
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

BaselineChatSnapshot _snapshot({
  String? signalsDate = '2026-11-30',
  String? source = 'band',
  Map<String, num> signals = const {'hrv_rmssd': 42.125, 'sleep_duration': 390},
  Iterable<BaselineChatDay> history = const [],
  DateTime? trackingStart,
  BaselineSleepBreathingEstimate? estimate,
}) => BaselineChatSnapshot(
  generatedAt: DateTime(2026, 11, 30, 12),
  trackingStart: trackingStart ?? DateTime(2026, 11, 30),
  bandConnected: true,
  signalsDate: signalsDate,
  signals: signals,
  signalsSource: source,
  heartRate: 63,
  heartRateAt: DateTime.utc(2026, 11, 30, 16, 59),
  batteryPercent: 86,
  charging: false,
  storedAt: DateTime.utc(2026, 11, 30, 16, 58),
  receivedAt: DateTime.utc(2026, 11, 30, 17),
  uploadedAt: DateTime.utc(2026, 11, 30, 17, 1),
  history: history,
  sleepBreathingEstimate: estimate,
);
void main() {
  test(
    'sleep breathing summary stays distinct from canonical respiratory rate and verified today only',
    () {
      final estimate = BaselineSleepBreathingEstimate(
        date: '2026-11-30',
        medianBrpm: 19.3,
        sampleCount: 31,
        firstWindowEndSec:
            DateTime(2026, 11, 30, 2, 34).millisecondsSinceEpoch ~/ 1000,
        lastWindowEndSec:
            DateTime(2026, 11, 30, 6, 26).millisecondsSinceEpoch ~/ 1000,
        windows: const [],
      );
      final text = _snapshot(signals: {}, estimate: estimate).text;
      expect(text, contains('Respiratory rate: not available'));
      expect(
        text,
        contains(
          'descriptive median): 19.3 breaths/min from 31 accepted estimates',
        ),
      );
      expect(text, contains('not a validated whole-night reading'));
      expect(
        _snapshot(signals: {'respiratory_rate': 16}, estimate: estimate).text,
        isNot(contains('descriptive median')),
      );
      expect(
        _snapshot(signals: {}, estimate: estimate, source: 'import').text,
        isNot(contains('descriptive median')),
      );
      expect(
        _snapshot(
          signals: {},
          estimate: estimate,
          signalsDate: '2026-11-29',
        ).text,
        isNot(contains('descriptive median')),
      );
    },
  );
  test(
    'GPT snapshot includes only valid saved OpenStrap scores with attribution',
    () {
      final text = _snapshot(
        signals: {'recovery_score': 72, 'strain_score': 8.4},
      ).text;
      expect(text, contains('Recovery (estimate, not WHOOP score): 72 / 100'));
      expect(text, contains('Strain (estimate, not WHOOP score): 8.4 / 21'));
      final missing = _snapshot(
        signals: {'recovery_score': double.nan, 'strain_score': 22},
      ).text;
      expect(
        missing,
        contains('Recovery (estimate, not WHOOP score): not available'),
      );
      expect(
        missing,
        contains('Strain (estimate, not WHOOP score): not available'),
      );
    },
  );
  test(
    'automatic GPT selection uses only the offered text catalog and preserves a saved GPT choice',
    () {
      expect(
        baselineDefaultGptModel([
          'claude-anything',
          'gpt-image-1',
          'gpt-6.2-sol',
          'gpt-5.4-mini',
        ]),
        'gpt-6.2-sol',
      );
      expect(
        baselineDefaultGptModel([
          'gpt-6.2-sol',
          'gpt-5.4-mini',
        ], saved: 'gpt-5.4-mini'),
        'gpt-5.4-mini',
      );
      expect(
        baselineDefaultGptModel([
          'gpt-image-1',
          'gpt-4o-audio-preview',
          'other',
        ]),
        isNull,
      );
      expect(baselineDefaultGptModel([]), isNull);
    },
  );
  test(
    'snapshot carries actual values and separate observation/receipt/upload times',
    () {
      final text = _snapshot().text;
      expect(text, contains('Latest reported HR: 63 bpm'));
      expect(text, contains('HRV (RMSSD): 42.125 ms'));
      expect(text, contains('Sleep duration: 390 minutes'));
      expect(text, contains('Resting heart rate: not available'));
      expect(
        text,
        contains(
          'Original latest stored observation: 2026-11-30T16:58:00.000Z',
        ),
      );
      expect(
        text,
        contains('Phone last received band data: 2026-11-30T17:00:00.000Z'),
      );
      expect(
        text,
        contains('Last confirmed Baseline upload: 2026-11-30T17:01:00.000Z'),
      );
      expect(text, contains('No eligible daily history is available.'));
    },
  );
  test(
    '14-calendar-day history excludes old ownership, future/invalid dates and other sources',
    () {
      BaselineChatDay day(
        String date, {
        String source = 'band',
        int version = 1,
        num value = 41,
      }) => BaselineChatDay(
        date: date,
        source: source,
        algorithmVersion: version,
        signals: {'hrv_rmssd': value},
      );
      final history = [
        day('2026-11-16'),
        day('2026-11-17'),
        day('2026-11-29', source: 'vendor'),
        day('2026-11-30'),
        day('2026-11-30', version: 2, value: 55),
        day('2026-11-31'),
        day('2026-12-01'),
      ];
      final text = _snapshot(
        history: history,
        trackingStart: DateTime(2026, 11, 1),
      ).text;
      expect(text, contains('2026-11-17 — source: band'));
      expect(text, contains('2026-11-30 — source: band; algorithm 2'));
      expect(text, contains('HRV (RMSSD): 55 ms'));
      expect(text, isNot(contains('2026-11-16 —')));
      expect(text, isNot(contains('2026-11-29 —')));
      expect(text, isNot(contains('2026-11-31 —')));
      expect(text, isNot(contains('2026-12-01 —')));
      final owned = _snapshot(history: history).text;
      expect(owned, isNot(contains('2026-11-17 — source: band')));
    },
  );
  test(
    'cached or unverified daily signals and invalid values are never presented as today',
    () {
      final stale = _snapshot(
        signalsDate: '2026-11-29',
        signals: {'hrv_rmssd': 777},
      ).text;
      expect(stale, isNot(contains('777')));
      expect(stale, contains('was not substituted'));
      expect(
        _snapshot(source: 'unknown', signals: {'hrv_rmssd': 666}).text,
        isNot(contains('666')),
      );
      final invalid = _snapshot(
        signals: {
          'hrv_rmssd': double.nan,
          'resting_heart_rate': double.infinity,
          'sleep_duration': -1,
        },
      ).text;
      expect(invalid, isNot(contains('NaN')));
      expect(invalid, isNot(contains('Infinity')));
    },
  );
  test(
    'bookmark URLs never carry context, credentials, fragments, or arbitrary hosts',
    () {
      expect(
        baselineChatDestination(
          'https://chatgpt.com/c/saved-chat?q=health&token=secret#fragment',
        ).toString(),
        'https://chatgpt.com/c/saved-chat',
      );
      for (final value in [
        'https://evil.example/c/chat',
        'https://secret@chatgpt.com/c/chat',
        'chatgpt://conversation/chat',
        null,
      ]) {
        expect(
          baselineChatDestination(value).toString(),
          'https://chatgpt.com/',
        );
      }
    },
  );
  testWidgets(
    'preview shares its actual full text; canceled sharing neither copies nor opens an empty chat',
    (t) async {
      final share = _Sharing(), launcher = _Launcher();
      final originalShare = SharePlatform.instance,
          originalLauncher = UrlLauncherPlatform.instance;
      SharePlatform.instance = share;
      UrlLauncherPlatform.instance = launcher;
      final copies = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copies.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(() {
        SharePlatform.instance = originalShare;
        UrlLauncherPlatform.instance = originalLauncher;
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
        t.view.reset();
      });
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      final snapshot = _snapshot();
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              BaselineMotionScope(enabled: false, child: child!),
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () => showBaselineChatHandoff(
                  c,
                  snapshot: snapshot,
                  savedConversationUrl: 'https://chatgpt.com/c/saved-chat',
                ),
                child: const Text('Talk with GPT'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Talk with GPT'));
      await t.pumpAndSettle();
      expect(find.text(snapshot.text), findsOneWidget);
      expect(copies, isEmpty);
      expect(launcher.opened, isEmpty);
      await t.tap(find.text('Share WHOOP summary'));
      await t.pumpAndSettle();
      expect(share.texts, [snapshot.text]);
      expect(share.origins.single!.width, greaterThan(0));
      expect(copies, isEmpty);
      expect(launcher.opened, isEmpty);
      expect(find.textContaining('sent successfully'), findsNothing);
      await t.tap(find.text('Copy summary & open ChatGPT'));
      await t.pumpAndSettle();
      expect(copies, [snapshot.text]);
      expect(launcher.opened, ['https://chatgpt.com/c/saved-chat']);
      expect(
        find.text('Summary copied. Paste it into ChatGPT and send when ready.'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'summary review and actions remain usable on a narrow phone at large text',
    (t) async {
      t.view.physicalSize = const Size(320, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: BaselineMotionScope(enabled: false, child: child!),
          ),
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    showBaselineChatHandoff(c, snapshot: _snapshot()),
                child: const Text('Talk with GPT'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Talk with GPT'));
      await t.pumpAndSettle();
      expect(find.text('Share WHOOP summary'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
}
