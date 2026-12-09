import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/day_label.dart';
import '../data/local_repository.dart';
import '../state/app_state.dart';
import '../ui2/theme.dart';
import '../ui2/screens/metric_detail.dart' as original;
import '../ui2/screens/sleep_detail.dart';
import '../ui2/screens/readiness_detail.dart';
import '../ui2/screens/health_screen.dart';
import '../ui2/screens/circadian_detail.dart';
import '../ui2/screens/beats.dart';
import '../ui2/activity/day_strain.dart';
import 'view.dart';
import 'lava_backdrop.dart';
import 'metric_history.dart';
import 'metric_detail.dart';

/// Navigation/read projection of existing wearable metrics. No new algorithms.
const baselineSignalGroups = <String, List<String>>{
  'Heart & rhythm': ['resting_hr', 'hrv', 'hrv_cv', 'lf_hf', 'dip', 'hrr'],
  'Sleep': ['sleep', 'efficiency', 'deep', 'rem', 'nap_min'],
  'Breathing': ['resp_rate', 'brv'],
  'Activity & recovery': [
    'readiness',
    'strain',
    'stress',
    'steps',
    'active_min',
    'calories',
    'trimp',
  ],
  'Body & wear': ['skin_temp', 'wear'],
};

class BaselineSignalPoint {
  const BaselineSignalPoint(this.date, this.value);
  final String date;
  final double value;
}

class BaselineSignalHistory {
  const BaselineSignalHistory({this.points = const [], this.error});
  final List<BaselineSignalPoint> points;
  final String? error;
  BaselineSignalPoint? get latest => points.isEmpty ? null : points.last;
}

typedef BaselineLibraryLoader =
    Future<Map<String, BaselineSignalHistory>> Function();

/// Keep gaps, date precision and the repository's source/quality gates.
List<BaselineSignalPoint> baselineLibraryPoints(
  Object? raw, {
  required String key,
  required String since,
  required String until,
}) {
  if (raw is! List) return const [];
  final byDate = <String, double>{};
  for (final row in raw) {
    if (row is! Map || row['t'] is! num || row['v'] is! num) continue;
    final t = row['t'] as num, v = row['v'] as num;
    if (!t.isFinite || !v.isFinite || t.abs() > 8640000000000) continue;
    final date = dayLabelOf(
      DateTime.fromMillisecondsSinceEpoch(t.toInt() * 1000),
    );
    if (date.compareTo(since) < 0 || date.compareTo(until) > 0) continue;
    byDate[date] = v.toDouble();
  }
  final dates = byDate.keys.toList()..sort();
  return [for (final d in dates) BaselineSignalPoint(d, byDate[d]!)];
}

Future<Map<String, BaselineSignalHistory>> loadBaselineLibrary(
  LocalRepository repo, {
  required DateTime trackingStart,
  DateTime? now,
}) async {
  final since = dayLabelOf(trackingStart), until = todayLabel(now);
  final result = <String, BaselineSignalHistory>{};
  for (final key in baselineSignalGroups.values.expand((v) => v)) {
    if (key == 'skin_temp') {
      // This mixed-generation series is intentionally suppressed upstream.
      // Our existing qualified z-score detail is the separate supported path.
      result[key] = const BaselineSignalHistory();
      continue;
    }
    try {
      final chart = await repo.getChart(original.specOf(key).chartKey);
      result[key] = BaselineSignalHistory(
        points: baselineLibraryPoints(
          chart['points'],
          key: key,
          since: since,
          until: until,
        ),
      );
    } catch (_) {
      result[key] = const BaselineSignalHistory(
        error: 'Reading could not be loaded',
      );
    }
  }
  return result;
}

String _readingValue(String key, BaselineSignalPoint? point) {
  if (point == null) return '—';
  if (const [
    'sleep',
    'deep',
    'rem',
    'nap_min',
    'active_min',
    'wear',
  ].contains(key)) {
    final n = point.value.round();
    return '${n ~/ 60}h ${n % 60}m';
  }
  final n = point.value;
  return n == n.roundToDouble()
      ? '${n.round()}'
      : n.toStringAsFixed(key == 'lf_hf' || key == 'brv' ? 2 : 1);
}

void _push(BuildContext c, Widget screen) =>
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => screen));

class BaselineSignalsLibrary extends StatefulWidget {
  const BaselineSignalsLibrary({
    super.key,
    required this.trackingStart,
    this.loader,
    this.onMetric,
  });
  final DateTime trackingStart;
  final BaselineLibraryLoader? loader;
  final ValueChanged<String>? onMetric;
  @override
  State<BaselineSignalsLibrary> createState() => _BaselineSignalsLibraryState();
}

class _BaselineSignalsLibraryState extends State<BaselineSignalsLibrary> {
  late Future<Map<String, BaselineSignalHistory>> _readings = _load();
  Future<Map<String, BaselineSignalHistory>> _load() async {
    if (widget.loader != null) return widget.loader!();
    final repo = context.read<AppState>().repo;
    if (repo == null) throw StateError('Saved data is not ready yet');
    return loadBaselineLibrary(repo, trackingStart: widget.trackingStart);
  }

  void _open(String key) {
    if (widget.onMetric != null) {
      widget.onMetric!(key);
      return;
    }
    if (key == 'skin_temp') {
      _push(
        context,
        BaselineMetricDetail(
          metric: BaselineMetric.skinTemperature,
          trackingStart: widget.trackingStart,
        ),
      );
    } else {
      _push(context, original.MetricDetail(key));
    }
  }

  Widget _sectionLink(String label, String detail, Widget destination) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label, style: B.head),
        subtitle: Text(detail, style: B.cap),
        trailing: const BaselineGlyph('chevron', size: 14),
        onTap: () => _push(context, destination),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: BaselineLavaBackdrop(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back to overview',
                    onPressed: () => Navigator.pop(context),
                    icon: const BaselineGlyph('back', color: B.ink),
                  ),
                  const Expanded(
                    child: Text('All your signals', style: B.head),
                  ),
                  IconButton(
                    tooltip: 'Reload signal library',
                    onPressed: () => setState(() {
                      _readings = _load();
                    }),
                    icon: const BaselineGlyph('refresh'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<Map<String, BaselineSignalHistory>>(
                future: _readings,
                builder: (c, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: BaselineButton(
                        'Try loading again',
                        onTap: () => setState(() {
                          _readings = _load();
                        }),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(color: B.blue),
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                    children: [
                      const Text('Your band, in detail.', style: B.title),
                      const SizedBox(height: 10),
                      const Text(
                        'Saved readings, history and the details behind each signal. Missing readings remain empty.',
                        style: B.body,
                      ),
                      const SizedBox(height: 24),
                      for (final group in baselineSignalGroups.entries) ...[
                        Text(group.key, style: B.head),
                        const SizedBox(height: 10),
                        BaselineGlass(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 3,
                          ),
                          child: Column(
                            children: [
                              for (final key in group.value) ...[
                                Builder(
                                  builder: (_) {
                                    final spec = original.specOf(key),
                                        history =
                                            snapshot.data![key] ??
                                            const BaselineSignalHistory();
                                    final point = history.latest;
                                    final unit =
                                        const [
                                          'sleep',
                                          'deep',
                                          'rem',
                                          'nap_min',
                                          'active_min',
                                          'wear',
                                        ].contains(key)
                                        ? ''
                                        : spec.unit;
                                    final subtitle =
                                        history.error ??
                                        (key == 'skin_temp'
                                            ? 'Relative to your own baseline'
                                            : point == null
                                            ? 'No saved reading yet'
                                            : 'Latest saved · ${point.date}');
                                    return ListTile(
                                      key: ValueKey('library-$key'),
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(
                                        spec.icon,
                                        size: 19,
                                        color: B.secondary,
                                      ),
                                      title: Text(
                                        spec.title,
                                        style: B.body.copyWith(color: B.ink),
                                      ),
                                      subtitle: Text(subtitle, style: B.cap),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _readingValue(key, point),
                                            style: B.head,
                                          ),
                                          if (point != null && unit.isNotEmpty)
                                            Text(' $unit', style: B.cap),
                                          const SizedBox(width: 8),
                                          const BaselineGlyph(
                                            'chevron',
                                            size: 12,
                                          ),
                                        ],
                                      ),
                                      onTap: () => _open(key),
                                    );
                                  },
                                ),
                                if (key != group.value.last)
                                  const Divider(height: 1, color: B.line),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                      const Text('More detail', style: B.head),
                      const SizedBox(height: 8),
                      _sectionLink(
                        'Sleep architecture',
                        'Stages, timing, awakenings, sleep need and debt',
                        const SleepDetail(),
                      ),
                      _sectionLink(
                        'Recovery breakdown',
                        'Saved drivers, baseline and availability',
                        const ReadinessDetail(),
                      ),
                      _sectionLink(
                        'Activity & energy',
                        'Heart-rate range, zones, training load and total energy',
                        const DayStrainDetail(),
                      ),
                      _sectionLink(
                        'Beat timing',
                        'SDNN, rhythm, clean-beat coverage and overnight variability',
                        const Beats(),
                      ),
                      _sectionLink(
                        'Body clock',
                        'Sleep regularity, chronotype and circadian patterns',
                        const CircadianDetail(),
                      ),
                      _sectionLink(
                        'Health trends & observations',
                        'Full vitals, historical observations and findings',
                        const HealthScreen(),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
