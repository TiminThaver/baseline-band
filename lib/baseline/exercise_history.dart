import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/day_label.dart';
import '../data/local_repository.dart';
import '../health/health_workout_import.dart' show importedWorkoutTitle;
import '../models/activity_suggestion.dart';
import '../state/app_state.dart';
import '../ui2/activity/catalogue.dart';
import '../ui2/activity/picker.dart';
import '../ui2/revision.dart';
import '../ui2/screens/log_workout.dart';
import '../ui2/screens/workout_screen.dart';
import '../ui2/theme.dart';
import 'view.dart';
import 'lava_backdrop.dart';

class BaselineExerciseData {
  const BaselineExerciseData({
    this.workouts = const [],
    this.detected = const [],
  });
  final List<Map<String, dynamic>> workouts;
  final List<ActivitySuggestion> detected;
}

typedef BaselineExerciseLoader = Future<BaselineExerciseData> Function();

/// Saved sessions and unconfirmed detections stay separate. A heart-rate bout
/// is a proposal to review, never silently counted as a completed workout.
BaselineExerciseData baselineExerciseData(
  Iterable<Map<String, dynamic>> rows,
  Iterable<ActivitySuggestion> suggestions, {
  required DateTime trackingStart,
  required DateTime now,
}) {
  final from = trackingStart.millisecondsSinceEpoch ~/ 1000;
  final until = now.millisecondsSinceEpoch ~/ 1000;
  bool window(Object? start, Object? end) =>
      start is num &&
      end is num &&
      start.isFinite &&
      end.isFinite &&
      start >= from &&
      end > start &&
      end <= until;
  final saved = <String, Map<String, dynamic>>{};
  for (final row in rows) {
    final id = row['id'];
    if (id is! String ||
        id.isEmpty ||
        row['status'] != 'done' ||
        !window(row['start_ts'], row['end_ts'])) {
      continue;
    }
    saved[id] = Map.unmodifiable(row);
  }
  final workouts = saved.values.toList()
    ..sort((a, b) => (b['start_ts'] as num).compareTo(a['start_ts'] as num));
  final detected =
      suggestions
          .where(
            (s) =>
                s.kind == ActivityKind.workout &&
                s.status == ActivityReviewStatus.pending &&
                window(s.startTs, s.endTs) &&
                !workouts.any(
                  (w) =>
                      s.startTs < (w['end_ts'] as num) &&
                      s.endTs > (w['start_ts'] as num),
                ),
          )
          .toList()
        ..sort((a, b) => b.startTs.compareTo(a.startTs));
  return BaselineExerciseData(workouts: workouts, detected: detected);
}

Future<BaselineExerciseData> loadBaselineExerciseHistory(
  LocalRepository repo, {
  required DateTime trackingStart,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final rows = await repo.getSessions(
    from: trackingStart.millisecondsSinceEpoch ~/ 1000,
    to: at.millisecondsSinceEpoch ~/ 1000,
    includeDetected: false,
  );
  final suggestions = await repo.pendingActivities();
  return baselineExerciseData(
    rows,
    suggestions,
    trackingStart: trackingStart,
    now: at,
  );
}

class BaselineExerciseHistory extends StatefulWidget {
  const BaselineExerciseHistory({
    super.key,
    required this.trackingStart,
    this.loader,
    this.onOpenWorkout,
    this.onReview,
    this.onStart,
    this.onLog,
  });
  final DateTime trackingStart;
  final BaselineExerciseLoader? loader;
  final Future<void> Function(Map<String, dynamic>)? onOpenWorkout;
  final Future<void> Function(ActivitySuggestion)? onReview;
  final VoidCallback? onStart, onLog;
  @override
  State<BaselineExerciseHistory> createState() =>
      _BaselineExerciseHistoryState();
}

class _BaselineExerciseHistoryState extends State<BaselineExerciseHistory>
    with RevisionReload, WidgetsBindingObserver {
  late Future<BaselineExerciseData> _data = _load();
  String? _error;
  bool _opening = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<BaselineExerciseData> _load() async {
    if (widget.loader != null) {
      return widget.loader!();
    }
    final repo = context.read<AppState>().repo;
    if (repo == null) {
      throw StateError('Saved activity is not ready yet');
    }
    return loadBaselineExerciseHistory(
      repo,
      trackingStart: widget.trackingStart,
    );
  }

  @override
  void reload() {
    if (mounted) {
      setState(() {
        _data = _load();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  Future<void> _route(Widget destination) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => destination));
    if (mounted) reload();
  }

  Future<void> _open(Map<String, dynamic> row) async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      if (widget.onOpenWorkout != null) {
        await widget.onOpenWorkout!(row);
      } else {
        await openRecordedWorkout(context, row);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'This workout could not be opened. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _opening = false);
        reload();
      }
    }
  }

  Future<void> _review(ActivitySuggestion s) async {
    if (widget.onReview != null) {
      await widget.onReview!(s);
      if (mounted) reload();
      return;
    }
    await _route(
      LogWorkout(
        suggestion: s,
        start: DateTime.fromMillisecondsSinceEpoch(s.startTs * 1000),
        end: DateTime.fromMillisecondsSinceEpoch(s.endTs * 1000),
        activity: activityByName(s.sport),
        title: 'Review detected workout',
      ),
    );
  }

  String _when(int ts) {
    final at = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    final m = MaterialLocalizations.of(context);
    return '${m.formatMediumDate(at)} · ${m.formatTimeOfDay(TimeOfDay.fromDateTime(at))}';
  }

  String _duration(int start, int end) {
    final minutes = (end - start) ~/ 60;
    return minutes >= 60
        ? '${minutes ~/ 60}h ${minutes % 60}m'
        : '$minutes min';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: BaselineLavaBackdrop(
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Back to history',
                  onPressed: () => Navigator.pop(context),
                  icon: const BaselineGlyph('back', color: B.ink),
                ),
                const Expanded(child: Text('Exercise history', style: B.head)),
                IconButton(
                  tooltip: 'Reload exercise history',
                  onPressed: reload,
                  icon: const BaselineGlyph('refresh'),
                ),
              ],
            ),
            Expanded(
              child: FutureBuilder<BaselineExerciseData>(
                future: _data,
                builder: (c, snapshot) {
                  if (!snapshot.hasData && !snapshot.hasError) {
                    return const Center(
                      child: CircularProgressIndicator(color: B.blue),
                    );
                  }
                  final data = snapshot.data;
                  return RefreshIndicator(
                    onRefresh: () async {
                      reload();
                      try {
                        await _data;
                      } catch (_) {}
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(24, 14, 24, 32),
                      children: [
                        const Text(
                          'Your movement,\nover time.',
                          style: B.title,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Saved workouts and activity detected from your band’s heart rate and motion.',
                          style: B.body,
                        ),
                        const SizedBox(height: 20),
                        BaselineButton(
                          'Start a workout',
                          primary: true,
                          icon: 'arrow',
                          onTap:
                              widget.onStart ??
                              () => _route(
                                ActivityPicker(
                                  host: activityHost(context.read<AppState>()),
                                ),
                              ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: B.blueInk,
                          ),
                          onPressed:
                              widget.onLog ?? () => _route(const LogWorkout()),
                          child: const Text('Log a past workout'),
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(_error!, style: B.body),
                          ),
                        if (snapshot.hasError) ...[
                          const SizedBox(height: 16),
                          const Text(
                            'Exercise history could not be loaded.',
                            style: B.head,
                          ),
                          TextButton(
                            onPressed: reload,
                            child: const Text('Try again'),
                          ),
                        ] else if (data != null) ...[
                          if (data.detected.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            const Text(
                              'Detected · review before saving',
                              style: B.head,
                            ),
                            const SizedBox(height: 12),
                            for (final s in data.detected) ...[
                              BaselineGlass(
                                padding: EdgeInsets.zero,
                                child: ListTile(
                                  key: ValueKey('detected-${s.id}'),
                                  leading: const BaselineGlyph(
                                    'review',
                                    color: B.blueInk,
                                  ),
                                  title: const Text(
                                    'Possible workout',
                                    style: B.head,
                                  ),
                                  subtitle: Text(
                                    '${_when(s.startTs)}\n${_duration(s.startTs, s.endTs)} · Check type & times',
                                    style: B.cap,
                                  ),
                                  isThreeLine: true,
                                  trailing: const BaselineGlyph(
                                    'chevron',
                                    size: 14,
                                  ),
                                  onTap: () => _review(s),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ],
                          const SizedBox(height: 24),
                          const Text('Saved workouts', style: B.head),
                          const SizedBox(height: 12),
                          if (data.workouts.isEmpty)
                            const BaselineGlass(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('No saved workouts yet', style: B.head),
                                  SizedBox(height: 10),
                                  Text(
                                    'Detected activity appears here for review after syncing. You can also start a session or log one you already did.',
                                    style: B.body,
                                  ),
                                ],
                              ),
                            ),
                          for (final row in data.workouts) ...[
                            Builder(
                              builder: (c) {
                                final start = (row['start_ts'] as num).toInt(),
                                    end = (row['end_ts'] as num).toInt();
                                final activity = activityByName(
                                  row['type'] as String?,
                                );
                                final avg = row['avg_hr'],
                                    cal = row['calories'];
                                final source = row['source'] == 'auto'
                                    ? 'Detected & saved'
                                    : row['source'] == 'manual'
                                    ? 'Logged workout'
                                    : 'Recorded workout';
                                return BaselineGlass(
                                  padding: EdgeInsets.zero,
                                  child: ListTile(
                                    key: ValueKey('exercise-${row['id']}'),
                                    leading: Icon(
                                      activity?.icon ??
                                          Icons.fitness_center_outlined,
                                      color: B.blueInk,
                                    ),
                                    title: Text(
                                      activity?.displayName(c) ??
                                          importedWorkoutTitle(row['type']),
                                      style: B.head,
                                    ),
                                    subtitle: Text(
                                      '${_when(start)}\n${[_duration(start, end), if (avg is num && avg.isFinite && avg > 0) '${avg.round()} bpm avg', if (cal is num && cal.isFinite && cal >= 0) '${cal.round()} kcal', source].join(' · ')}',
                                      style: B.cap,
                                    ),
                                    isThreeLine: true,
                                    trailing: const BaselineGlyph(
                                      'chevron',
                                      size: 14,
                                    ),
                                    onTap: _opening ? null : () => _open(row),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                          ],
                          const SizedBox(height: 16),
                          Text(
                            'History starts ${dayLabelOf(widget.trackingStart)}. Detections are suggestions; unrecorded workouts and unavailable measurements are not filled in.',
                            style: B.cap,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
