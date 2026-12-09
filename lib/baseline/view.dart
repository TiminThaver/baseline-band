// A small collector companion to Baseline. Measurements arrive from the band;
// the product illustration is decorative and never encodes a measurement.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'mini_trend.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../ui2/theme.dart';
import 'band_object.dart';
import 'liquid_glass_dock.dart';
import 'lava_backdrop.dart';
import 'metric_history.dart';
import 'sleep_blocks.dart';
import 'sleep_breathing_summary.dart';
import '../data/day_label.dart';

class BaselineViewData {
  const BaselineViewData({
    this.heartRate,
    this.heartRateAt,
    this.battery,
    this.charging,
    this.bandConnected = false,
    this.chargingEventAt,
    this.signals = const {},
    this.absenceSummaries = const {},
    this.sleepBreathingEstimate,
    this.sleepBlocks = const [],
    this.historyDays = const [],
    this.historyReady = true,
    this.historyError,
    this.now,
    required this.bandStatus,
    this.storedAt,
    this.receivedAt,
    this.uploadedAt,
    required this.trackingStart,
    this.linked = false,
    this.busy = false,
    this.queued = 0,
    this.error,
  });
  final int? heartRate, battery;
  final DateTime? heartRateAt;
  final bool? charging;
  final bool bandConnected;
  final DateTime? chargingEventAt;
  final Map<String, num> signals;
  final Map<String, String> absenceSummaries;
  final BaselineSleepBreathingEstimate? sleepBreathingEstimate;

  /// Saved sleeps from the 24 hours before today's last wake.
  final List<BaselineSleepBlock> sleepBlocks;
  final List<BaselineMetricDay> historyDays;
  final bool historyReady;
  final String? historyError;
  final DateTime? now;
  final String bandStatus;
  final DateTime? storedAt, receivedAt, uploadedAt;
  final DateTime trackingStart;
  final bool linked, busy;
  final int queued;
  final String? error;
  bool get oldHistory => storedAt != null && storedAt!.isBefore(trackingStart);
}

class BaselineGlyph extends StatelessWidget {
  const BaselineGlyph(
    this.name, {
    super.key,
    this.color = B.secondary,
    this.size = 20,
  });
  final String name;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/baseline/icons/$name.svg',
    width: size,
    height: size,
    excludeFromSemantics: true,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

class BaselineGlass extends StatelessWidget {
  const BaselineGlass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.elevated = true,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool elevated;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      gradient: B.glass,
      borderRadius: BorderRadius.circular(B.radius),
      border: Border.all(color: B.white),
      boxShadow: elevated
          ? const [
              BoxShadow(color: B.shadow, blurRadius: 24, offset: Offset(0, 10)),
            ]
          : const [],
    ),
    child: child,
  );
}

class BaselineButton extends StatelessWidget {
  const BaselineButton(
    this.label, {
    super.key,
    required this.onTap,
    this.icon = 'arrow',
    this.primary = false,
  });
  final String label, icon;
  final VoidCallback? onTap;
  final bool primary;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: primary ? const Color(0xFF254A7A) : null,
      gradient: primary ? null : B.glass,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: B.white),
      boxShadow: const [
        BoxShadow(color: B.shadow, blurRadius: 12, offset: Offset(0, 5)),
      ],
    ),
    child: _surface(
      Material(
        color: B.clear,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                BaselineGlyph(
                  icon,
                  color: primary ? B.white : B.blueInk,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: B.body.copyWith(
                      color: primary ? B.white : B.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _surface(Widget child) => primary
      ? ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: BaselineLavaBackdrop(surface: true, child: child),
        )
      : child;
}

class BaselineView extends StatefulWidget {
  const BaselineView({
    super.key,
    required this.data,
    required this.onConnect,
    required this.onSync,
    required this.onSettings,
    required this.onTracker,
    required this.onChat,
    this.onMetrics,
    this.onAllSignals,
    this.onMetric,
    this.chatOpening = false,
    this.onDayMetric,
    this.onHistoryRefresh,
    this.onExerciseHistory,
    this.onExplore,
    this.standalone = false,
  });
  final BaselineViewData data;
  final bool standalone;
  final VoidCallback onConnect, onSync, onSettings, onTracker, onChat;
  final VoidCallback? onMetrics, onAllSignals;
  final ValueChanged<BaselineMetric>? onMetric;
  final bool chatOpening;
  final void Function(BaselineMetric metric, String date)? onDayMetric;
  final VoidCallback? onHistoryRefresh;
  final VoidCallback? onExerciseHistory;
  final VoidCallback? onExplore;
  @override
  State<BaselineView> createState() => _BaselineViewState();
}

class _BaselineViewState extends State<BaselineView> {
  int _tab = 0;
  final ScrollController _scroll = ScrollController();
  DateTime? _lastChargingHaptic;
  final _moreSignals = GlobalKey();
  final List<({DateTime at, double value})> _liveReadings = [];

  @override
  void initState() {
    super.initState();
    _rememberLiveReading();
  }

  void _rememberLiveReading() {
    final d = widget.data;
    if (!d.bandConnected) {
      _liveReadings.clear();
      return;
    }
    final at = d.heartRateAt;
    if (at == null || d.heartRate == null) return;
    if (_liveReadings.isNotEmpty && !at.isAfter(_liveReadings.last.at)) return;
    _liveReadings.add((at: at, value: d.heartRate!.toDouble()));
    _liveReadings.removeWhere((r) => at.difference(r.at).inSeconds > 60);
    if (_liveReadings.length > 40) _liveReadings.removeAt(0);
  }

  void _selectTab(int tab) {
    setState(() => _tab = tab);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BaselineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _rememberLiveReading();
    final before = oldWidget.data;
    final now = widget.data;
    final event = now.chargingEventAt;
    // A reconnect or initial cached true is not a charging-start event. Only
    // a fresh band event arriving across an already connected link can tap.
    if (before.bandConnected &&
        now.bandConnected &&
        before.charging != true &&
        now.charging == true &&
        event != null &&
        event != _lastChargingHaptic &&
        DateTime.now().difference(event).inSeconds.abs() <= 90 &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _lastChargingHaptic = event;
      HapticFeedback.lightImpact();
    }
  }

  String _time(DateTime? date, {String empty = 'Not yet received'}) {
    if (date == null) return empty;
    final d = date.toLocal();
    final m = MaterialLocalizations.of(context);
    return '${m.formatShortDate(d)} · ${m.formatTimeOfDay(TimeOfDay.fromDateTime(d))} ${d.timeZoneName}';
  }

  Widget _header() => Row(
    children: [
      Image.asset(
        'assets/baseline/brand-mark.png',
        width: 42,
        height: 42,
        excludeFromSemantics: true,
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.standalone ? 'Your band' : 'WHOOP 4.0', style: B.brand),
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Baseline Band · ${widget.data.bandStatus}',
                    style: B.cap.copyWith(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 6),
                if (widget.data.bandConnected)
                  const Icon(Icons.circle, size: 7, color: Color(0xFF4DBF78)),
              ],
            ),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Band settings',
        onPressed: widget.onSettings,
        icon: const BaselineGlyph('settings'),
      ),
    ],
  );

  List<double?> _savedTrend(BaselineMetric metric) {
    final today = todayLabel(widget.data.now);
    final days = {
      for (final day in widget.data.historyDays) day.date: day.signals,
    };
    return [
      for (var ago = 6; ago >= 0; ago--)
        (ago == 0
                ? widget.data.signals[metric.key]
                : days[dayLabelBefore(today, ago)]?[metric.key])
            ?.toDouble(),
    ];
  }

  Widget _signalRow(BaselineMetric metric) {
    final d = widget.data;
    final raw = d.signals[metric.key];
    final candidate = d.sleepBreathingEstimate;
    final estimate =
        metric == BaselineMetric.breathing &&
            raw == null &&
            candidate?.date == todayLabel(d.now)
        ? candidate
        : null;
    final combined =
        metric == BaselineMetric.sleep &&
        raw != null &&
        d.sleepBlocks.length > 1;
    final value =
        estimate?.medianBrpm ??
        (combined ? combinedSleepMinutes(d.sleepBlocks) : raw);
    final detail = estimate != null
        ? 'Sleep-window estimate'
        : combined
        ? '${d.sleepBlocks.length} sleeps · 24 hours'
        : raw == null
        ? 'Tap to see why'
        : null;
    final unit = switch (metric) {
      BaselineMetric.hrv => 'ms',
      BaselineMetric.restingHr => 'bpm',
      BaselineMetric.breathing => 'br/min',
      _ => '',
    };
    return Material(
      color: B.clear,
      child: InkWell(
        key: ValueKey('metric-${metric.key}'),
        borderRadius: BorderRadius.circular(16),
        onTap: widget.onMetric == null
            ? widget.onMetrics
            : () => widget.onMetric!(metric),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: LayoutBuilder(
            builder: (context, box) {
              final chart =
                  _savedTrend(metric).any((v) => v != null && v.isFinite) &&
                  box.maxWidth >= 290 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.2;
              return Row(
                children: [
                  BaselineGlyph(metric.icon, size: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          metric.title,
                          style: B.body.copyWith(fontSize: 13, color: B.ink),
                        ),
                        if (detail != null)
                          Text(
                            detail,
                            style: B.cap.copyWith(fontSize: 9, height: 1.25),
                          ),
                      ],
                    ),
                  ),
                  if (chart) ...[
                    SizedBox(
                      width: 58,
                      height: 30,
                      child: BaselineMiniTrend(
                        values: _savedTrend(metric),
                        dotted: metric != BaselineMetric.sleep,
                        label: '${metric.title} saved daily trend',
                      ),
                    ),
                    const SizedBox(width: 9),
                  ],
                  Expanded(
                    flex: 5,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            metric.format(value),
                            textAlign: TextAlign.right,
                            style: B.brand.copyWith(
                              fontSize: 19,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -.8,
                            ),
                          ),
                        ),
                        if (value != null && unit.isNotEmpty) ...[
                          const SizedBox(width: 3),
                          Text(
                            unit,
                            style: B.cap.copyWith(fontSize: 10, color: B.ink),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const BaselineGlyph('chevron', size: 12),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _bandBattery() {
    final d = widget.data;
    if (d.battery == null && d.charging != true) return const SizedBox.shrink();
    final label = d.charging == true
        ? '${d.bandConnected ? 'Band charging' : 'Charging last reported'}${d.battery == null ? '' : ' · ${d.battery}%'}'
        : '${d.battery}%';
    return Semantics(
      label: d.charging == true ? label : 'Band battery · $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: B.white.withValues(alpha: .72),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: B.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              d.charging == true
                  ? Icons.battery_charging_full_rounded
                  : Icons.battery_full_rounded,
              size: 18,
              color: d.charging == true && d.bandConnected
                  ? B.blueInk
                  : const Color(0xFF45966A),
            ),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                label,
                style: B.cap.copyWith(fontSize: 10, color: B.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bandHero() {
    final d = widget.data;
    return SizedBox(
      height: 224 * MediaQuery.textScalerOf(context).scale(1),
      child: Row(
        children: [
          Expanded(
            flex: 46,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    const BaselineGlyph('heart', size: 19),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        'Live heart rate',
                        style: B.body.copyWith(fontSize: 13),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          d.heartRate?.toString() ?? '—',
                          style: B.number.copyWith(
                            fontFamily: d.heartRate == null
                                ? B.number.fontFamily
                                : 'Doto',
                            fontVariations: const [FontVariation('ROND', 100)],
                            fontSize: 96,
                            height: 1.15,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -4,
                          ),
                        ),
                      ),
                    ),
                    if (d.heartRate != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 11),
                        child: Text(
                          'bpm',
                          style: B.body.copyWith(fontSize: 13),
                        ),
                      ),
                  ],
                ),
                if (_liveReadings.isNotEmpty)
                  SizedBox(
                    height: 26,
                    child: BaselineMiniTrend(
                      values: _liveReadings.map((r) => r.value).toList(),
                      dotted: false,
                      label: 'Observed heart rate this session',
                    ),
                  ),
                if (d.heartRate == null)
                  const Text('Awaiting a reading', style: B.cap),
              ],
            ),
          ),
          Expanded(
            flex: 54,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Transform.scale(
                    scale: 1.05,
                    child: BaselineBandObject(
                      charging: d.charging == true && d.bandConnected,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 1,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _bandBattery(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 13),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: B.cap),
        const SizedBox(height: 4),
        Text(value, style: B.body.copyWith(color: B.ink)),
      ],
    ),
  );
  Widget _signal(String label, String metric, String unit, String icon) {
    final value = widget.data.signals[metric];
    final candidate = widget.data.sleepBreathingEstimate;
    final sleepBreathing =
        metric == 'respiratory_rate' &&
            value == null &&
            candidate?.date == todayLabel(widget.data.now)
        ? candidate
        : null;
    final spec = BaselineMetric.values.firstWhere((m) => m.key == metric);
    final blocks = widget.data.sleepBlocks;
    final combined =
        spec == BaselineMetric.sleep && value != null && blocks.length > 1;
    final display = spec.format(
      sleepBreathing?.medianBrpm ??
          (combined ? combinedSleepMinutes(blocks) : value),
    );
    return Expanded(
      child: BaselineGlass(
        padding: EdgeInsets.zero,
        child: Material(
          color: B.clear,
          child: InkWell(
            key: ValueKey('metric-$metric'),
            borderRadius: BorderRadius.circular(B.radius),
            onTap: widget.onMetric == null
                ? widget.onMetrics
                : () => widget.onMetric!(spec),
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      BaselineGlyph(icon, size: 17),
                      const SizedBox(width: 7),
                      Expanded(child: Text(label, style: B.cap)),
                      const BaselineGlyph('chevron', size: 12),
                    ],
                  ),
                  const SizedBox(height: 13),
                  Text(
                    display,
                    style: B.brand.copyWith(fontWeight: FontWeight.w400),
                  ),
                  Text(
                    sleepBreathing != null
                        ? 'Sleep-window estimate\n${sleepBreathing.sampleCount} estimates · breaths/min'
                        : value == null
                        ? widget.data.absenceSummaries[metric] ??
                              (spec == BaselineMetric.breathing ||
                                      spec == BaselineMetric.recovery ||
                                      spec == BaselineMetric.strain ||
                                      spec == BaselineMetric.skinTemperature ||
                                      spec == BaselineMetric.stress
                                  ? 'Tap to see why'
                                  : 'Awaiting data')
                        : combined
                        ? '${blocks.length} sleeps · 24 hours'
                        : unit,
                    style: B.cap,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overview() {
    final d = widget.data;
    final local = (d.now ?? DateTime.now()).toLocal();
    final m = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(m.formatMediumDate(local), style: B.title)),
            IconButton(
              tooltip: widget.standalone ? 'Sync band' : 'Sync band and send',
              onPressed: d.busy ? null : widget.onSync,
              icon: const BaselineGlyph('refresh', color: B.blueInk, size: 19),
            ),
          ],
        ),
        _bandHero(),
        const SizedBox(height: 16),
        BaselineGlass(
          elevated: false,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 7),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      d.sleepBlocks.length > 1
                          ? 'Sleep & daily signals'
                          : 'Last night',
                      style: B.brand.copyWith(fontSize: 21),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _selectTab(1),
                    child: Text(
                      'View history →',
                      style: B.body.copyWith(color: B.blueInk, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              for (final metric in BaselineMetric.values.take(4)) ...[
                _signalRow(metric),
                if (metric != BaselineMetric.breathing)
                  const Divider(height: 1, color: B.line),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed:
                widget.onAllSignals ??
                () => Scrollable.ensureVisible(
                  _moreSignals.currentContext!,
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                ),
            child: Text(
              'Explore your daily signals →',
              style: B.body.copyWith(color: B.blueInk, fontSize: 14),
            ),
          ),
        ),
        const SizedBox(height: 72),
        Padding(
          key: _moreSignals,
          padding: const EdgeInsets.only(bottom: 16),
          child: const Text('More signals', style: B.head),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _signal('Recovery', 'recovery_score', 'estimate · / 100', 'heart'),
            const SizedBox(width: 12),
            _signal('Strain', 'strain_score', 'estimate · / 21', 'pulse'),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _signal(
              'Skin temperature',
              'skin_temperature_deviation',
              'SD from baseline',
              'temperature',
            ),
            const SizedBox(width: 12),
            _signal(
              'Stress',
              'stress_score',
              'overnight estimate · / 100',
              'stress',
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _signal('Steps', 'steps', 'counted steps', 'steps'),
            const SizedBox(width: 12),
            _signal(
              'Active energy',
              'active_calories',
              'estimated kcal',
              'energy',
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Calculated on this phone from saved band data.',
                style: B.cap,
              ),
            ),
            TextButton(
              onPressed: widget.onMetrics,
              child: const Text('Details', style: B.cap),
            ),
          ],
        ),
        if (d.oldHistory)
          TextButton(
            onPressed: () => _selectTab(1),
            child: const Row(
              children: [
                BaselineGlyph('info', size: 17),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Older band history is excluded from today.',
                    style: B.cap,
                  ),
                ),
                BaselineGlyph('chevron', size: 15),
              ],
            ),
          ),
        const SizedBox(height: 10),
        if (!widget.standalone)
          BaselineGlass(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Image.asset(
                      'assets/baseline/brand-mark.png',
                      width: 28,
                      height: 28,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Text('Baseline connection', style: B.head),
                    ),
                    const BaselineGlyph('lock', size: 16),
                  ],
                ),
                const SizedBox(height: 10),
                if (!d.linked) ...[
                  const Text(
                    'Connect once for automatic delivery to your tracker.',
                    style: B.body,
                  ),
                  const SizedBox(height: 12),
                  BaselineButton(
                    d.busy ? 'Connecting…' : 'Connect Baseline',
                    onTap: d.busy ? null : widget.onConnect,
                  ),
                ] else
                  TextButton(
                    onPressed: () => _selectTab(1),
                    child: Text(
                      d.busy
                          ? 'Sending saved readings…'
                          : d.queued > 0
                          ? '${d.queued} batches waiting to send'
                          : 'Automatic uploads enabled',
                      style: B.body.copyWith(color: B.blueInk),
                    ),
                  ),
              ],
            ),
          ),
        if (d.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(d.error!, style: B.body),
          ),
        const SizedBox(height: 16),
        if (!widget.standalone)
          BaselineButton(
            'Open my tracker',
            onTap: widget.onTracker,
            icon: 'overview',
          ),
        const SizedBox(height: 16),
        const Text(
          'iOS controls background time. Reopening catches up automatically.',
          style: B.cap,
        ),
      ],
    );
  }

  Widget _history() {
    final d = widget.data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Reading history', style: B.title),
        const SizedBox(height: 10),
        const Text(
          'Your recorded days. Choose a signal to explore it.',
          style: B.body,
        ),
        const SizedBox(height: 24),
        if (widget.onExerciseHistory != null) ...[
          BaselineGlass(
            padding: EdgeInsets.zero,
            child: ListTile(
              key: const ValueKey('exercise-history-entry'),
              leading: const BaselineGlyph('exercise', color: B.blueInk),
              title: const Text('Exercise history', style: B.head),
              subtitle: const Text(
                'Saved workouts & detected activity',
                style: B.cap,
              ),
              trailing: const BaselineGlyph('chevron', size: 14),
              onTap: widget.onExerciseHistory,
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (d.historyError != null) ...[
          BaselineGlass(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.historyError!, style: B.body),
                const SizedBox(height: 12),
                BaselineButton(
                  'Reload saved readings',
                  onTap: widget.onHistoryRefresh ?? widget.onSync,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (d.historyDays.isEmpty && d.historyError == null) ...[
          BaselineGlass(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.historyReady
                      ? 'No recorded days yet'
                      : 'Loading saved readings…',
                  style: B.head,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Saved days appear here automatically, including days with only some signals available.',
                  style: B.body,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        for (final day in d.historyDays.reversed) ...[
          BaselineGlass(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                  color: B.clear,
                  child: InkWell(
                    onTap: widget.onDayMetric == null
                        ? null
                        : () => widget.onDayMetric!(
                            BaselineMetric.sleep,
                            day.date,
                          ),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 13),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  day.date == todayLabel(d.now)
                                      ? 'TODAY'
                                      : day.date ==
                                            dayLabelBefore(todayLabel(d.now), 1)
                                      ? 'YESTERDAY'
                                      : 'RECORDED DAY',
                                  style: B.kicker,
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatFullDate(DateTime.parse(day.date)),
                                  style: B.head,
                                ),
                              ],
                            ),
                          ),
                          const BaselineGlyph('chevron', size: 14),
                        ],
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1, color: B.line),
                const SizedBox(height: 8),
                for (
                  var row = 0;
                  row < (BaselineMetric.values.length + 1) ~/ 2;
                  row++
                )
                  Row(
                    children: [
                      for (final metric
                          in BaselineMetric.values.skip(row * 2).take(2))
                        Expanded(
                          child: Material(
                            color: B.clear,
                            child: InkWell(
                              key: ValueKey(
                                'history-${day.date}-${metric.key}',
                              ),
                              borderRadius: BorderRadius.circular(12),
                              onTap: widget.onDayMetric == null
                                  ? null
                                  : () => widget.onDayMetric!(metric, day.date),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 11,
                                  horizontal: 4,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        BaselineGlyph(metric.icon, size: 14),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            metric.title,
                                            style: B.cap,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      metric.format(day.signals[metric.key]),
                                      style: B.head.copyWith(color: B.blueInk),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 8),
        Text(
          widget.standalone ? 'Band data' : 'Delivery details',
          style: B.head,
        ),
        const SizedBox(height: 12),
        BaselineGlass(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detail('Latest stored observation', _time(d.storedAt)),
              const Divider(color: B.line, height: 1),
              _detail('Phone last received data', _time(d.receivedAt)),
              const Divider(color: B.line, height: 1),
              if (!widget.standalone)
                _detail(
                  'Last confirmed by Baseline',
                  _time(d.uploadedAt, empty: 'No upload confirmed yet'),
                ),
              if (!widget.standalone) const Divider(color: B.line, height: 1),
              _detail(
                'Tracking starts',
                MaterialLocalizations.of(
                  context,
                ).formatShortDate(d.trackingStart),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          widget.standalone
              ? 'Readings are saved on this iPhone. Use Export and backup in Band settings to make a copy.'
              : d.oldHistory
              ? 'The stored observation predates your first wear. It remains on this phone with its original date and is excluded from Baseline uploads.'
              : 'Saved measurements upload automatically after connection. Missing measurements remain empty.',
          style: B.body,
        ),
        const SizedBox(height: 20),
        if (!widget.standalone)
          BaselineButton(
            'Open my tracker',
            onTap: widget.onTracker,
            icon: 'overview',
          ),
      ],
    );
  }

  Widget _nav(String label, String icon, bool selected, VoidCallback onTap) =>
      Expanded(
        child: Semantics(
          selected: selected,
          child: TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              foregroundColor: B.ink,
              backgroundColor: B.clear,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BaselineGlyph(icon, color: selected ? B.ink : B.secondary),
                const SizedBox(height: 5),
                Text(
                  label,
                  style: B.cap.copyWith(color: selected ? B.ink : B.secondary),
                ),
              ],
            ),
          ),
        ),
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
                  padding: const EdgeInsets.fromLTRB(24, 17, 18, 15),
                  child: _header(),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        bottom: 12,
                        child: ListView(
                          controller: _scroll,
                          // Content moves beneath the floating material; enough
                          // trailing space keeps the final action above it.
                          padding: const EdgeInsets.fromLTRB(24, 12, 24, 126),
                          children: [_tab == 0 ? _overview() : _history()],
                        ),
                      ),
                      Positioned(
                        left: 18,
                        right: 18,
                        bottom: 12,
                        child: BaselineLiquidGlassDock(
                          selectedIndex: _tab,
                          itemCount: widget.onExplore == null ? 3 : 4,
                          child: Row(
                            children: [
                              _nav(
                                'Overview',
                                'overview',
                                _tab == 0,
                                () => _selectTab(0),
                              ),
                              _nav(
                                'History',
                                'timeline',
                                _tab == 1,
                                () => _selectTab(1),
                              ),
                              if (widget.onExplore != null)
                                _nav(
                                  'Explore',
                                  'compass',
                                  false,
                                  widget.onExplore!,
                                ),
                              _nav(
                                widget.chatOpening
                                    ? 'Opening GPT…'
                                    : 'Talk with GPT',
                                'chat',
                                false,
                                widget.onChat,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
