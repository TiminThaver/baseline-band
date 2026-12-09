import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/baseline/exercise_history.dart';
import 'package:openstrap_edge/baseline/view.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/models/activity_suggestion.dart';
import 'support/pair_ui_support.dart';
import 'support/bundled_fonts.dart';

final firstWear = DateTime(2026, 11, 30);
final now = DateTime(2026, 12, 6, 12);
int stamp(int day, int hour) =>
    DateTime(2026, 12, day, hour).millisecondsSinceEpoch ~/ 1000;
Map<String, dynamic> workout(String id, int day, {int hour = 8}) => {
  'id': id,
  'start_ts': stamp(day, hour),
  'end_ts': stamp(day, hour) + 3600,
  'status': 'done',
  'type': 'run',
  'source': 'manual',
  'avg_hr': 140,
};
ActivitySuggestion suggestion(
  String id,
  int day, {
  int hour = 10,
  ActivityKind kind = ActivityKind.workout,
}) => ActivitySuggestion(
  id: id,
  kind: kind,
  startTs: stamp(day, hour),
  endTs: stamp(day, hour) + 1200,
  revision: 1,
);

class _Repo extends LocalRepository {
  int? from, to;
  bool? detected;
  @override
  Future<List<Map<String, dynamic>>> getSessions({
    int? from,
    int? to,
    bool includeDetected = true,
  }) async {
    this.from = from;
    this.to = to;
    detected = includeDetected;
    return [workout('saved', 5)];
  }

  @override
  Future<List<ActivitySuggestion>> pendingActivities() async => [
    suggestion('proposal', 5),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  test(
    'history preserves true windows, rejects old/future/live rows and keeps detections separate',
    () {
      final result = baselineExerciseData(
        [
          workout('older', 3),
          workout('newest', 5),
          workout('newest', 5),
          {...workout('live', 6), 'status': 'live'},
          {...workout('bad', 5), 'end_ts': double.nan},
          {
            ...workout('previous-owner', 3),
            'start_ts':
                firstWear
                    .subtract(const Duration(days: 2))
                    .millisecondsSinceEpoch ~/
                1000,
          },
          workout('future', 7),
        ],
        [
          suggestion('review', 5),
          suggestion('overlap', 5, hour: 8),
          suggestion('nap', 5, kind: ActivityKind.nap),
          ActivitySuggestion(
            id: 'closed',
            kind: ActivityKind.workout,
            startTs: stamp(5, 11),
            endTs: stamp(5, 12),
            revision: 1,
            status: ActivityReviewStatus.discarded,
          ),
        ],
        trackingStart: firstWear,
        now: now,
      );
      expect(result.workouts.map((w) => w['id']), ['newest', 'older']);
      expect(result.detected.map((w) => w.id), ['review']);
      expect(result.workouts.first['calories'], isNull);
    },
  );
  test(
    'loader queries every saved session since first wear through repository seam',
    () async {
      final repo = _Repo();
      final data = await loadBaselineExerciseHistory(
        repo,
        trackingStart: firstWear,
        now: now,
      );
      expect(repo.from, firstWear.millisecondsSinceEpoch ~/ 1000);
      expect(repo.to, now.millisecondsSinceEpoch ~/ 1000);
      expect(repo.detected, false);
      expect(data.workouts.single['id'], 'saved');
      expect(data.detected.single.id, 'proposal');
    },
  );
  testWidgets(
    'saved detail, detection review, start and logging are all actionable',
    (t) async {
      final opened = <String>[], reviewed = <String>[];
      var starts = 0, logs = 0;
      await pumpPair(
        t,
        BaselineExerciseHistory(
          trackingStart: firstWear,
          loader: () async => BaselineExerciseData(
            workouts: [workout('saved', 5)],
            detected: [suggestion('review', 5)],
          ),
          onOpenWorkout: (w) async {
            opened.add(w['id'] as String);
          },
          onReview: (s) async {
            reviewed.add(s.id);
          },
          onStart: () => starts++,
          onLog: () => logs++,
        ),
        brightness: Brightness.light,
        size: const Size(390, 844),
      );
      await expectLater(
        find.byType(BaselineExerciseHistory),
        matchesGoldenFile('goldens/baseline_exercise_history.png'),
      );
      await t.tap(find.text('Start a workout'));
      await t.tap(find.text('Log a past workout'));
      final detected = find.byKey(const ValueKey('detected-review'));
      await t.ensureVisible(detected);
      await t.tap(detected);
      await t.pumpAndSettle();
      final saved = find.byKey(const ValueKey('exercise-saved'));
      await t.ensureVisible(saved);
      await t.tap(saved);
      await t.pumpAndSettle();
      expect(opened, ['saved']);
      expect(reviewed, ['review']);
      expect(starts, 1);
      expect(logs, 1);
      expect(find.textContaining('0 kcal'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'review completion reloads saved history without reopening screen',
    (t) async {
      var saved = false;
      await pumpPair(
        t,
        BaselineExerciseHistory(
          trackingStart: firstWear,
          loader: () async => saved
              ? BaselineExerciseData(workouts: [workout('confirmed', 5)])
              : BaselineExerciseData(detected: [suggestion('proposal', 5)]),
          onReview: (s) async {
            saved = true;
          },
        ),
        brightness: Brightness.light,
      );
      await t.tap(find.byKey(const ValueKey('detected-proposal')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('detected-proposal')), findsNothing);
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('exercise-confirmed')),
        100,
      );
      expect(find.byKey(const ValueKey('exercise-confirmed')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'read errors offer retry instead of claiming there are no workouts',
    (t) async {
      var reads = 0;
      await pumpPair(
        t,
        BaselineExerciseHistory(
          trackingStart: firstWear,
          loader: () async {
            if (reads++ == 0) throw StateError('failed');
            return const BaselineExerciseData();
          },
        ),
        brightness: Brightness.light,
      );
      expect(find.text('No saved workouts yet'), findsNothing);
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.text('No saved workouts yet'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('History tab links directly to exercise history', (t) async {
    var opens = 0;
    await pumpPair(
      t,
      BaselineView(
        data: BaselineViewData(
          bandStatus: 'Connected',
          trackingStart: firstWear,
        ),
        onConnect: () {},
        onSync: () {},
        onSettings: () {},
        onTracker: () {},
        onChat: () {},
        onExerciseHistory: () => opens++,
      ),
      brightness: Brightness.light,
    );
    await t.tap(find.text('History'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('exercise-history-entry')));
    expect(opens, 1);
  });
}
