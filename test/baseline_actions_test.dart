import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/baseline/sync.dart';
import 'package:openstrap_edge/baseline/screen.dart';
import 'package:openstrap_edge/baseline/metric_history.dart';
import 'package:openstrap_edge/baseline/metric_detail.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/coach/coach_chatgpt.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:openstrap_edge/ui2/screens/coach.dart';
import 'support/pair_ui_support.dart';

class _ConnectedAuth extends ChatGptAuth {
  int catalogReads = 0;
  @override
  bool get sharing => true;
  @override
  Future<void> load({bool trusted = false}) async {}
  @override
  Future<List<String>> listModels() async {
    catalogReads++;
    return ['gpt-image-1', 'gpt-6.2-sol'];
  }
}

class _ConnectedCoach extends CoachConfig {
  _ConnectedCoach(ChatGptAuth auth) : super(chatgpt: auth);
  @override
  Future<void> refreshKeyOnResume() async {}
}

void main() {
  testWidgets(
    'pairing welcome remains usable at large text on a narrow phone',
    (t) async {
      await pumpPair(
        t,
        const BaselineWelcome(),
        brightness: Brightness.light,
        textScale: 1.5,
        size: const Size(320, 700),
      );
      await t.scrollUntilVisible(find.text('Pair my WHOOP'), 200);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'the real GPT action passes actual readings into the in-app coach; sign-in stays explicit',
    (t) async {
      final app = AppState.forTesting();
      final sync = BaselineSync()
        ..ready = true
        ..trackingStart = DateTime.parse(dayLabelBefore(todayLabel(), 2)!)
        ..historyDays = [
          BaselineMetricDay(
            date: dayLabelBefore(todayLabel(), 1)!,
            signals: const {'hrv_rmssd': 39},
          ),
        ]
        ..readingsLoaded = true
        ..dailyDate = todayLabel()
        ..dailyValues = {'hrv_rmssd': 47, 'sleep_duration': 283}
        ..chatUrl = 'https://chatgpt.com/c/test-saved-conversation';
      SharedPreferences.setMockInitialValues({});
      final auth = _ConnectedAuth();
      final coach = _ConnectedCoach(auth);
      await pumpPair(
        t,
        BaselineScreen(
          connection: sync,
          breathingNoteLoader: (_) async =>
              'Not enough usable overnight intervals.',
          historyLoader: () async => [
            BaselineMetricDay(
              date: dayLabelBefore(todayLabel(), 1)!,
              signals: const {'hrv_rmssd': 39},
            ),
            BaselineMetricDay(
              date: todayLabel(),
              signals: const {'hrv_rmssd': 47, 'sleep_duration': 283},
            ),
          ],
        ),
        wrap: (child) => MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: app),
            ChangeNotifierProvider<CoachConfig>.value(value: coach),
          ],
          child: child,
        ),
        brightness: Brightness.light,
        size: const Size(390, 844),
      );
      await t.tap(find.text('Talk with GPT'));
      await t.pumpAndSettle();
      expect(find.byType(CoachScreen), findsNothing);
      expect(
        auth.catalogReads,
        0,
        reason: 'An accidental tab tap must not contact GPT',
      );
      expect(find.text('Review with GPT'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(auth.catalogReads, 0);
      expect(find.byType(CoachScreen), findsNothing);
      await t.tap(find.text('Talk with GPT'));
      await t.pumpAndSettle();
      await t.tap(find.text('Send summary & start chat'));
      await t.pumpAndSettle();
      final conversation = t.widget<CoachScreen>(find.byType(CoachScreen));
      expect(find.byType(CoachSetup), findsNothing);
      expect(coach.model, 'gpt-6.2-sol');
      expect(conversation.initialMessage, contains('47 ms'));
      expect(conversation.initialMessage, contains('283 minutes'));
      expect(conversation.initialMessage, contains('Current daily signals'));
      Navigator.of(t.element(find.byType(CoachScreen))).pop();
      await t.pumpAndSettle();
      await t.tap(find.text('Talk with GPT'));
      await t.pumpAndSettle();
      expect(find.byType(CoachScreen), findsNothing);
      await t.tap(find.text('Send summary & start chat'));
      await t.pumpAndSettle();
      expect(find.byType(CoachScreen), findsOneWidget);
      expect(
        auth.catalogReads,
        1,
        reason:
            'The saved GPT choice is reused without setup on subsequent taps',
      );
      Navigator.of(t.element(find.byType(CoachScreen))).pop();
      await t.pumpAndSettle();
      for (final metric in BaselineMetric.values) {
        final tile = find.byKey(ValueKey('metric-${metric.key}'));
        await t.ensureVisible(tile);
        await t.tap(tile);
        await t.pumpAndSettle();
        expect(
          t
              .widget<BaselineMetricDetail>(find.byType(BaselineMetricDetail))
              .metric,
          metric,
        );
        await t.tap(find.byTooltip('Back to overview'));
        await t.pumpAndSettle();
      }
      await t.tap(find.text('History'));
      await t.pumpAndSettle();
      expect(find.text('YESTERDAY'), findsOneWidget);
      final oldHrv = find.byKey(
        ValueKey('history-${dayLabelBefore(todayLabel(), 1)!}-hrv_rmssd'),
      );
      await t.ensureVisible(oldHrv);
      await t.tap(oldHrv);
      await t.pumpAndSettle();
      expect(
        t
            .widget<BaselineMetricDetail>(find.byType(BaselineMetricDetail))
            .initialDate,
        dayLabelBefore(todayLabel(), 1),
      );
      expect(find.text('39'), findsWidgets);
      await t.tap(find.byTooltip('Back to overview'));
      await t.pumpAndSettle();
      await t.tap(find.text('Overview'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Connect Baseline'), 200);
      await t.pumpAndSettle();
      await t.tap(find.text('Connect Baseline'));
      await t.pumpAndSettle();
      expect(find.text('Baseline tracker password'), findsOneWidget);
      await t.tap(find.text('Connect & enable uploads'));
      await t.pumpAndSettle();
      expect(find.text('Enter your tracker password.'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(sync.connected, false);
      await t.tap(find.byTooltip('Band settings'));
      await t.pumpAndSettle();
      expect(find.text('Your connections'), findsOneWidget);
      expect(find.text('Advanced band details'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      sync.dispose();
      coach.dispose();
      app.dispose();
    },
  );
}
