import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/day_label.dart';
import '../ui2/theme.dart';
import 'metric_history.dart';
import 'sleep_blocks.dart';
import 'view.dart';
import 'lava_backdrop.dart';
import 'breathing_status.dart';
import 'breathing_windows.dart';
import 'sleep_breathing_summary.dart';

typedef BaselineHistoryLoader = Future<List<BaselineMetricDay>> Function();
typedef BaselineBreathingNoteLoader = Future<String?> Function(String date);

class BaselineMetricDetail extends StatefulWidget {
  const BaselineMetricDetail({
    super.key,
    required this.metric,
    required this.trackingStart,
    this.loader,
    this.now,
    this.initialDate,
    this.breathingNoteLoader,
    this.metricNoteLoader,
    this.breathingWindowsLoader,
    this.sleepBreathingLoader,
    this.sleepBlocks = const [],
  });
  final BaselineMetric metric;
  final DateTime trackingStart;
  final BaselineHistoryLoader? loader;
  final DateTime? now;
  final String? initialDate;
  final BaselineBreathingNoteLoader? breathingNoteLoader;
  final Future<String?> Function(BaselineMetric metric, String date)?
  metricNoteLoader;
  final Future<List<BaselineBreathingWindow>> Function(String date)?
  breathingWindowsLoader;
  final Future<BaselineSleepBreathingEstimate?> Function(String date)?
  sleepBreathingLoader;
  final List<BaselineSleepBlock> sleepBlocks;
  @override
  State<BaselineMetricDetail> createState() => _BaselineMetricDetailState();
}

class _BaselineMetricDetailState extends State<BaselineMetricDetail> {
  late BaselineMetric _metric = widget.metric;
  late Future<List<BaselineMetricDay>> _readings = _load();
  late String _selected = widget.initialDate ?? todayLabel(widget.now);
  int _range = 7;
  final Map<String, Future<String?>> _notes = {};
  final Map<String, Future<List<BaselineBreathingWindow>>> _breathingWindows =
      {};
  final Map<String, Future<BaselineSleepBreathingEstimate?>> _sleepBreathing =
      {};

  @override
  void initState() {
    super.initState();
    if (_selected.compareTo(dayLabelBefore(todayLabel(widget.now), 6)!) < 0) {
      _range = 30;
    }
  }

  Future<List<BaselineMetricDay>> _load() =>
      widget.loader?.call() ??
      loadBaselineMetricHistory(
        trackingStart: widget.trackingStart,
        now: widget.now,
      );

  void _refresh() {
    setState(() {
      _notes.clear();
      _breathingWindows.clear();
      _sleepBreathing.clear();
      _readings = _load();
    });
  }

  List<String> get _dates => [
    for (var back = _range - 1; back >= 0; back--)
      if (dayLabelBefore(
            todayLabel(widget.now),
            back,
          )!.compareTo(dayLabelOf(widget.trackingStart)) >=
          0)
        dayLabelBefore(todayLabel(widget.now), back)!,
  ];

  String _date(String label) =>
      MaterialLocalizations.of(context).formatFullDate(DateTime.parse(label));

  Widget _back() => IconButton(
    tooltip: 'Back to overview',
    onPressed: () => Navigator.of(context).pop(),
    icon: const BaselineGlyph('back', color: B.ink),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: BaselineLavaBackdrop(
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 24, 9),
                  child: Row(
                    children: [
                      _back(),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Your daily signals', style: B.head),
                      ),
                      IconButton(
                        tooltip: 'Refresh saved readings',
                        onPressed: _refresh,
                        icon: const BaselineGlyph('refresh', color: B.blueInk),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: FutureBuilder<List<BaselineMetricDay>>(
                    future: _readings,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: BaselineGlass(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Readings could not be loaded',
                                  style: B.head,
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Your saved data is still on this phone. Try loading it again.',
                                  style: B.body,
                                ),
                                const SizedBox(height: 16),
                                BaselineButton('Try again', onTap: _refresh),
                              ],
                            ),
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(color: B.blue),
                        );
                      }
                      return _content(snapshot.data!);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _content(List<BaselineMetricDay> readings) {
    final byDate = {for (final day in readings) day.date: day};
    final dates = _dates;
    final selected = byDate[_selected];
    final value = selected?.signals[_metric.key];
    final values = [
      for (final date in dates) byDate[date]?.signals[_metric.key]?.toDouble(),
    ];
    final known = values.whereType<double>().toList();
    final blocks = widget.sleepBlocks;
    final combined =
        _metric == BaselineMetric.sleep &&
        value != null &&
        blocks.length > 1 &&
        _selected == todayLabel(widget.now);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 30),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final metric in BaselineMetric.values)
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    shape: const StadiumBorder(),
                    label: Text(metric.title),
                    avatar: BaselineGlyph(
                      metric.icon,
                      size: 15,
                      color: _metric == metric ? B.blueInk : B.secondary,
                    ),
                    selected: _metric == metric,
                    showCheckmark: false,
                    selectedColor: B.selected,
                    backgroundColor: B.white.withValues(alpha: .55),
                    side: const BorderSide(color: B.white),
                    labelStyle: B.cap.copyWith(
                      color: _metric == metric ? B.blueInk : B.secondary,
                    ),
                    onSelected: (_) => setState(() => _metric = metric),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 25),
        Text(_metric.title, style: B.title),
        const SizedBox(height: 8),
        Text(_date(_selected), style: B.body),
        const SizedBox(height: 18),
        if (_metric == BaselineMetric.breathing && value == null)
          FutureBuilder<BaselineSleepBreathingEstimate?>(
            future: _sleepBreathing.putIfAbsent(
              _selected,
              () =>
                  widget.sleepBreathingLoader?.call(_selected) ??
                  loadBaselineSleepBreathingEstimate(
                    _selected,
                    trackingStart: widget.trackingStart,
                  ),
            ),
            builder: (context, result) {
              if (result.hasError) {
                return BaselineGlass(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'The sleep-window estimate could not be loaded.',
                        style: B.body,
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _sleepBreathing.remove(_selected)),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                );
              }
              final estimate = result.data;
              if (result.connectionState != ConnectionState.done ||
                  estimate == null ||
                  estimate.date != _selected) {
                return const SizedBox.shrink();
              }
              final material = MaterialLocalizations.of(context);
              String stamp(int t) {
                final date = DateTime.fromMillisecondsSinceEpoch(t * 1000);
                return '${material.formatShortMonthDay(date)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: BaselineGlass(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Sleep-window estimate', style: B.head),
                      const SizedBox(height: 12),
                      Text(
                        estimate.medianBrpm.toStringAsFixed(1),
                        key: const ValueKey('sleep-breathing-estimate-value'),
                        style: B.number.copyWith(fontSize: 44),
                      ),
                      const Text('breaths / min', style: B.cap),
                      const SizedBox(height: 12),
                      Text(
                        'Median of ${estimate.sampleCount} accepted estimates during detected sleep; not a validated whole-night reading.',
                        style: B.body,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'First accepted estimate: ${stamp(estimate.firstWindowEndSec)}\nLast accepted estimate: ${stamp(estimate.lastWindowEndSec)}',
                        style: B.cap,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Latest accepted sleep estimates',
                        style: B.cap,
                      ),
                      for (final window in estimate.windows)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(stamp(window.epochSeconds), style: B.cap),
                              Text(
                                '${window.breathsPerMinute.toStringAsFixed(1)} breaths / min',
                                style: B.head,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        BaselineGlass(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BaselineGlyph(_metric.icon, color: B.blueInk),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      _metric == BaselineMetric.breathing && value == null
                          ? 'Whole-night estimate unavailable'
                          : _selected == todayLabel(widget.now)
                          ? 'Today’s reading'
                          : 'Saved reading',
                      style: B.head,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                _metric.format(combined ? combinedSleepMinutes(blocks) : value),
                key: const ValueKey('metric-detail-value'),
                style: B.number.copyWith(
                  fontSize: _metric == BaselineMetric.breathing && value == null
                      ? 28
                      : 52,
                ),
              ),
              Text(
                value == null
                    ? 'No reading recorded for this day'
                    : combined
                    ? '${blocks.length} sleeps · 24 hours before you last woke'
                    : _metric.unit,
                style: B.body,
              ),
              if (_metric == BaselineMetric.skinTemperature &&
                  selected?.skinBaselineNights != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Personal baseline: ${selected!.skinBaselineNights} usable nights',
                  style: B.cap,
                ),
                const Text(
                  'At least 3 prior usable nights are required.',
                  style: B.cap,
                ),
              ],
              if (combined) ...[
                const SizedBox(height: 14),
                for (final (i, block) in blocks.indexed)
                  KeyedSubtree(
                    key: ValueKey('sleep-block-$i'),
                    child: _fact(
                      _span(block),
                      BaselineMetric.sleep.format(block.minutes),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Below, history and stages count only the sleep that ended on each day.',
                  style: B.cap,
                ),
              ],
              if ((_metric == BaselineMetric.breathing ||
                      _metric == BaselineMetric.recovery ||
                      _metric == BaselineMetric.strain ||
                      _metric == BaselineMetric.skinTemperature ||
                      _metric == BaselineMetric.stress) &&
                  value == null) ...[
                const SizedBox(height: 18),
                const Text('Why no reading?', style: B.head),
                const SizedBox(height: 8),
                FutureBuilder<String?>(
                  future: _notes.putIfAbsent(
                    '${_metric.key}:$_selected',
                    () =>
                        widget.metricNoteLoader?.call(_metric, _selected) ??
                        (_metric == BaselineMetric.breathing
                            ? widget.breathingNoteLoader?.call(_selected)
                            : null) ??
                        loadBaselineMetricNote(_metric, _selected),
                  ),
                  builder: (context, reason) {
                    if (reason.hasError) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'The saved explanation could not be loaded.',
                            style: B.body,
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _notes.remove('${_metric.key}:$_selected');
                            }),
                            child: const Text('Try again'),
                          ),
                        ],
                      );
                    }
                    if (_metric == BaselineMetric.breathing &&
                        reason.connectionState == ConnectionState.done &&
                        reason.data?.startsWith('HF peak unstable across') ==
                            true) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'The whole-night calculation did not pass its signal-consistency check. This calculation is not a diagnosis of your breathing.',
                            style: B.body,
                          ),
                          ExpansionTile(
                            title: const Text(
                              'Calculation details',
                              style: B.cap,
                            ),
                            tilePadding: EdgeInsets.zero,
                            children: [Text(reason.data!, style: B.body)],
                          ),
                        ],
                      );
                    }
                    return Text(
                      reason.connectionState != ConnectionState.done
                          ? 'Checking this day’s recorded signal…'
                          : reason.data ??
                                'No specific reason was stored with this day. Missing readings stay unavailable.',
                      style: B.body,
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (_metric == BaselineMetric.breathing) ...[
          BaselineGlass(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Qualified breathing windows', style: B.head),
                const SizedBox(height: 8),
                const Text(
                  'Saved short-window estimates during sleep or quiet rest. '
                  'These are separate from the overnight average, which stays '
                  'unavailable when its signal is unstable.',
                  style: B.body,
                ),
                const SizedBox(height: 12),
                FutureBuilder<List<BaselineBreathingWindow>>(
                  future: _breathingWindows.putIfAbsent(
                    _selected,
                    () =>
                        (widget.breathingWindowsLoader ??
                        loadBaselineBreathingWindows)(_selected),
                  ),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'The saved windows could not be loaded.',
                            style: B.body,
                          ),
                          TextButton(
                            onPressed: () => setState(
                              () => _breathingWindows.remove(_selected),
                            ),
                            child: const Text('Try again'),
                          ),
                        ],
                      );
                    }
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Text(
                        'Checking saved windows…',
                        style: B.body,
                      );
                    }
                    final windows = snapshot.data ?? const [];
                    if (windows.isEmpty) {
                      return const Text(
                        'No qualified breathing windows were saved for this day.',
                        style: B.body,
                      );
                    }
                    final material = MaterialLocalizations.of(context);
                    return Column(
                      children: [
                        for (final window in windows.take(6))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Wrap(
                              spacing: 16,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  material.formatTimeOfDay(
                                    TimeOfDay.fromDateTime(
                                      DateTime.fromMillisecondsSinceEpoch(
                                        window.epochSeconds * 1000,
                                      ),
                                    ),
                                  ),
                                  style: B.cap,
                                ),
                                Text(
                                  '${window.breathsPerMinute.toStringAsFixed(1)} breaths / min',
                                  style: B.head,
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        BaselineGlass(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Your history', style: B.head)),
                  for (final range in [7, 30])
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: _range == range
                              ? B.selected
                              : B.clear,
                          foregroundColor: B.blueInk,
                          minimumSize: const Size(42, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                        ),
                        onPressed: () => setState(() {
                          _range = range;
                          if (!_dates.contains(_selected)) {
                            _selected = todayLabel(widget.now);
                          }
                        }),
                        child: Text(
                          '${range}D',
                          style: B.cap.copyWith(color: B.blueInk),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (known.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Text(
                    'No readings for this period yet. Your history will build as the band records usable data.',
                    style: B.body,
                  ),
                )
              else ...[
                Semantics(
                  label:
                      '${_metric.title} history chart. Select a date in the readings below for details.',
                  child: LayoutBuilder(
                    builder: (context, constraints) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (event) {
                        final index =
                            ((event.localPosition.dx / constraints.maxWidth)
                                        .clamp(0, 1) *
                                    (dates.length - 1))
                                .round();
                        setState(() => _selected = dates[index]);
                      },
                      child: SizedBox(
                        height: 155,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _HistoryPainter(
                            values,
                            dates.indexOf(_selected),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatShortDate(DateTime.parse(dates.first)),
                      style: B.cap,
                    ),
                    Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatShortDate(DateTime.parse(dates.last)),
                      style: B.cap,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _fact(
                  MaterialLocalizations.of(
                    context,
                  ).formatShortDate(DateTime.parse(_selected)),
                  _metric.format(value),
                ),
                Text(
                  '${known.length} recorded ${known.length == 1 ? 'day' : 'days'} · gaps stay empty',
                  style: B.cap,
                ),
                const SizedBox(height: 4),
                Text(
                  'Observed range: ${_metric.format(known.reduce(math.min))} – ${_metric.format(known.reduce(math.max))}',
                  style: B.cap,
                ),
              ],
            ],
          ),
        ),
        if (_metric == BaselineMetric.sleep && value != null) ...[
          const SizedBox(height: 18),
          BaselineGlass(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Estimated sleep stages', style: B.head),
                const SizedBox(height: 12),
                for (final entry in {
                  'light_min': 'Light',
                  'deep_min': 'Deep',
                  'rem_min': 'REM',
                }.entries)
                  _fact(
                    entry.value,
                    BaselineMetric.sleep.format(
                      selected?.sleepDetails[entry.key],
                    ),
                  ),
                _fact(
                  'Sleep efficiency',
                  selected?.sleepDetails['sleep_efficiency'] == null
                      ? '—'
                      : '${selected!.sleepDetails['sleep_efficiency']!.round()}%',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Unavailable stages are not estimated from the total.',
                  style: B.cap,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        BaselineGlass(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Recorded days', style: B.head),
              const SizedBox(height: 7),
              for (final date in dates.reversed)
                Material(
                  color: date == _selected
                      ? B.selected.withValues(alpha: .55)
                      : B.clear,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _selected = date),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              MaterialLocalizations.of(
                                context,
                              ).formatShortDate(DateTime.parse(date)),
                              style: B.body,
                            ),
                          ),
                          Text(
                            _metric.format(byDate[date]?.signals[_metric.key]),
                            style: B.head,
                          ),
                          const SizedBox(width: 9),
                          const BaselineGlyph('chevron', size: 13),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text('About ${_metric.title.toLowerCase()}', style: B.head),
        const SizedBox(height: 8),
        Text(_metric.explanation, style: B.body),
        const SizedBox(height: 12),
        Text(
          'Source: WHOOP band · calculated on this phone. Dates use your local calendar. Daily summaries do not supply an exact observation time.${selected?.algorithmVersion == null ? '' : ' Algorithm ${selected!.algorithmVersion}.'}',
          style: B.cap,
        ),
      ],
    );
  }

  String _span(BaselineSleepBlock block) {
    final l = MaterialLocalizations.of(context);
    String time(DateTime t) => l.formatTimeOfDay(TimeOfDay.fromDateTime(t));
    return '${l.formatShortMonthDay(block.start)} · ${time(block.start)} – ${time(block.end)}';
  }

  Widget _fact(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(child: Text(label, style: B.body)),
        Text(value, style: B.head),
      ],
    ),
  );
}

class _HistoryPainter extends CustomPainter {
  _HistoryPainter(this.values, this.selected);
  final List<double?> values;
  final int selected;
  @override
  void paint(Canvas canvas, Size size) {
    final known = values.whereType<double>().toList();
    if (known.isEmpty) return;
    final min = known.reduce(math.min), max = known.reduce(math.max);
    final spread = math.max(max - min, math.max(max.abs() * .12, 1.0));
    final low = min < 0 ? min - spread * .2 : math.max(0, min - spread * .2);
    final high = max + spread * .2;
    final grid = Paint()
      ..color = B.line
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = 10 + (size.height - 20) * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    Offset point(int i, double value) => Offset(
      values.length == 1
          ? size.width / 2
          : 6 + (size.width - 12) * i / (values.length - 1),
      10 + (size.height - 20) * (1 - (value - low) / (high - low)),
    );
    final stroke = Paint()
      ..color = B.blue
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) continue;
      final p = point(i, value);
      if (i > 0 && values[i - 1] != null) {
        canvas.drawLine(point(i - 1, values[i - 1]!), p, stroke);
      }
      canvas.drawCircle(p, i == selected ? 5 : 3, Paint()..color = B.blue);
      if (i == selected) canvas.drawCircle(p, 2.5, Paint()..color = B.white);
    }
  }

  @override
  bool shouldRepaint(covariant _HistoryPainter old) => true;
}
