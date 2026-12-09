import 'package:flutter/material.dart';
import '../ui2/theme.dart';
import '../ui2/screens/calm_breathing.dart';
import '../ui2/screens/day_timeline.dart';
import '../ui2/screens/readiness_detail.dart';
import '../ui2/screens/sleep_tab.dart';
import '../ui2/activity/day_strain.dart';
import '../ui2/profile/alarm.dart';
import '../ui2/profile/devices.dart';
import 'exercise_history.dart';
import 'lava_backdrop.dart';
import 'signals_library.dart';
import 'view.dart';

/// A focused companion to Overview. Account settings and optional integrations
/// live in Settings; workouts and detections share Exercise history.
enum BaselineFeature {
  signals(
    'Your readings',
    'All your signals',
    'Heart, breathing, temperature & more',
    'pulse',
  ),
  exercise(
    'Your readings',
    'Exercise history',
    'Workouts & detected activity',
    'exercise',
  ),
  timeline(
    'Your readings',
    'Day timeline',
    'Heart rate, movement & events',
    'timeline',
  ),
  sleep(
    'Sleep & recovery',
    'Sleep details',
    'Stages, timing & bedtime planning',
    'moon',
  ),
  recovery(
    'Sleep & recovery',
    'Recovery drivers',
    'The signals behind your estimate',
    'heart',
  ),
  strain(
    'Sleep & recovery',
    'Strain & energy',
    'Daily load & heart-rate zones',
    'load',
  ),
  alarm('Band tools', 'Wrist alarm', 'Set an alarm on your band', 'alarm'),
  breathe(
    'Band tools',
    'Guided breathing',
    'Take a moment to slow down',
    'breath',
  ),
  devices('Band tools', 'Your devices', 'Connection & band controls', 'band');

  const BaselineFeature(this.group, this.title, this.detail, this.glyph);
  final String group, title, detail, glyph;

  Widget destination(DateTime firstWear) => switch (this) {
    signals => BaselineSignalsLibrary(trackingStart: firstWear),
    exercise => BaselineExerciseHistory(trackingStart: firstWear),
    timeline => const DayTimelineScreen(),
    sleep => Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text('Sleep details'),
        backgroundColor: const Color(0xFFF7F8FC),
      ),
      body: const SafeArea(child: SleepTab()),
    ),
    recovery => const ReadinessDetail(),
    strain => const DayStrainDetail(),
    alarm => const AlarmScreen(),
    breathe => const CalmBreathing(),
    devices => const MyDevices(),
  };
}

class BaselineExplore extends StatelessWidget {
  const BaselineExplore({super.key, required this.trackingStart, this.onOpen});
  final DateTime trackingStart;
  final ValueChanged<BaselineFeature>? onOpen;

  void _open(BuildContext context, BaselineFeature feature) {
    if (onOpen != null) {
      onOpen!(feature);
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => feature.destination(trackingStart)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: BaselineLavaBackdrop(
      tone: BaselineLavaTone.rose,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 24, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back to overview',
                        onPressed: () => Navigator.pop(context),
                        icon: const BaselineGlyph('back', color: B.ink),
                      ),
                      const SizedBox(width: 4),
                      const Text('Baseline Band', style: B.head),
                      const Spacer(),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                    children: [
                      const Text('Explore', style: B.title),
                      const SizedBox(height: 6),
                      const Text(
                        'Readings, recovery & band tools.',
                        style: B.body,
                      ),
                      const SizedBox(height: 26),
                      for (final group
                          in BaselineFeature.values
                              .map((f) => f.group)
                              .toSet()) ...[
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 10),
                          child: Text(group, style: B.head),
                        ),
                        _group(context, group),
                        const SizedBox(height: 24),
                      ],
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'Detailed views may include older device records. Check the date on each reading.',
                          style: B.cap,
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

  Widget _group(BuildContext context, String group) {
    final features = BaselineFeature.values
        .where((f) => f.group == group)
        .toList();
    return BaselineGlass(
      padding: EdgeInsets.zero,
      elevated: false,
      child: Material(
        color: B.clear,
        borderRadius: BorderRadius.circular(B.radius),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < features.length; i++) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18),
                  child: Divider(height: 1, thickness: 1, color: B.line),
                ),
              _row(context, features[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, BaselineFeature feature) => Semantics(
    button: true,
    child: InkWell(
      key: ValueKey('feature-${feature.name}'),
      onTap: () => _open(context, feature),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
        child: Row(
          children: [
            BaselineGlyph(feature.glyph, size: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(feature.title, style: B.head.copyWith(fontSize: 14)),
                  const SizedBox(height: 3),
                  Text(feature.detail, style: B.cap),
                ],
              ),
            ),
            const SizedBox(width: 10),
            const BaselineGlyph('chevron', size: 11),
          ],
        ),
      ),
    ),
  );
}
