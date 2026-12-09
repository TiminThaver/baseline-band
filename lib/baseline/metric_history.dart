import '../data/day_label.dart';
import '../data/db.dart';
import 'payload.dart';
import 'daily_readings.dart';

enum BaselineMetric {
  sleep('sleep_duration', 'Sleep', 'moon', 'recorded sleep'),
  hrv('hrv_rmssd', 'HRV', 'pulse', 'ms · RMSSD'),
  restingHr('resting_heart_rate', 'Resting HR', 'heart', 'bpm'),
  breathing('respiratory_rate', 'Breathing', 'lungs', 'breaths / min'),
  recovery('recovery_score', 'Recovery', 'heart', 'estimate · / 100'),
  strain('strain_score', 'Strain', 'load', 'estimate · / 21'),
  skinTemperature(
    'skin_temperature_deviation',
    'Skin temperature',
    'temperature',
    'SD from your baseline',
  ),
  stress('stress_score', 'Stress', 'stress', 'overnight estimate · / 100'),
  steps('steps', 'Steps', 'steps', 'counted steps'),
  activeCalories(
    'active_calories',
    'Active energy',
    'energy',
    'estimated kcal',
  );

  const BaselineMetric(this.key, this.title, this.icon, this.unit);
  final String key, title, icon, unit;

  String format(num? value) {
    if (value == null) return '—';
    if (this == sleep) {
      final minutes = value.round();
      return '${minutes ~/ 60}h ${minutes % 60}m';
    }
    if (this == skinTemperature) {
      return '${value > 0 ? '+' : ''}${value.toStringAsFixed(2)}';
    }
    return this == breathing || this == strain
        ? value.toStringAsFixed(1)
        : '${value.round()}';
  }

  String get explanation => switch (this) {
    sleep =>
      'Recorded sleep is calculated on this phone from saved band data. '
          'Sleep stages below are estimates, not a clinical sleep study.',
    hrv =>
      'RMSSD describes variation between successive pulse intervals. '
          'This is a wrist-derived overnight estimate, not an ECG measurement.',
    restingHr =>
      'Resting heart rate comes from the recorded overnight data. '
          'It is separate from the live heart rate on your overview.',
    breathing =>
      'The overnight breathing estimate needs usable beat-timing '
          'data. If the recorded signal cannot support it, it stays unavailable.',
    recovery =>
      'A readiness estimate from your overnight signals and personal '
          'baseline, on a 0–100 scale. It is not WHOOP’s proprietary recovery '
          'score. It stays unavailable until the saved analysis supports it.',
    strain =>
      'A cardiovascular load estimate from saved waking heart rate, '
          'your profile and personal baseline, on a 0–21 scale. It is not '
          'WHOOP’s proprietary strain score and can increase as today’s data arrives.',
    skinTemperature =>
      'Your saved overnight skin-temperature trend, in standard deviations (SD) '
          'from your own baseline. The band’s relative sensor signal is not a '
          'calibrated temperature in °C or a body-temperature reading. At least '
          'three prior usable nights and a qualified signal are needed.',
    stress =>
      'An overnight autonomic stress estimate from the distribution of usable '
          'pulse intervals, on a 0–100 scale. It describes the recorded night, '
          'not your current mood or all-day stress. Missing beat data stays unavailable.',
    steps =>
      'Saved counts from supported band or phone pedometer coverage, resolved '
          'by the existing analysis. Uncovered time is not filled with estimated '
          'steps. A day without a usable count stays unavailable; wrist counts '
          'can differ from actual footsteps.',
    activeCalories =>
      'An estimate of active energy from saved waking heart rate, recorded walking '
          'cadence and your profile where inputs are available, in kilocalories. '
          'It excludes total daily energy and is not a direct '
          'measurement of energy expenditure.',
  };
}

class BaselineMetricDay {
  const BaselineMetricDay({
    required this.date,
    required this.signals,
    this.sleepDetails = const {},
    this.algorithmVersion,
    this.skinBaselineNights,
  });
  final String date;
  final Map<String, num> signals, sleepDetails;
  final int? algorithmVersion, skinBaselineNights;
}

/// The same saved daily projection and provenance filter as the overview and
/// uploader. This reads existing results; it never computes or fills a metric.
List<BaselineMetricDay> baselineMetricDays(
  List<Map<String, Object?>> rows,
  String since,
  String until,
) {
  final result = <BaselineMetricDay>[];
  for (final row in rows) {
    final samples = baselineDailySamples([row], since, until);
    if (row['source'] != 'band' || samples.isEmpty) continue;
    final extra = <String, num>{};
    for (final key in [
      'light_min',
      'deep_min',
      'rem_min',
      'sleep_efficiency',
    ]) {
      final value = row[key];
      final max = key == 'sleep_efficiency' ? 100 : 1440;
      if (value is num && value.isFinite && value >= 0 && value <= max) {
        extra[key] = value;
      }
    }
    result.add(
      BaselineMetricDay(
        date: row['date'] as String,
        signals: {
          for (final s in samples) s['metric'] as String: s['value'] as num,
        },
        sleepDetails: extra,
        algorithmVersion: int.tryParse('${row['algo_version']}'),
        skinBaselineNights: (row['skin_baseline_nights'] as num?)?.toInt(),
      ),
    );
  }
  result.sort((a, b) => a.date.compareTo(b.date));
  return result;
}

Future<List<BaselineMetricDay>> loadBaselineMetricHistory({
  required DateTime trackingStart,
  DateTime? now,
  int days = 30,
}) async {
  final until = todayLabel(now);
  final window = dayLabelBefore(until, days - 1)!;
  final firstWear = dayLabelOf(trackingStart);
  final since = window.compareTo(firstWear) < 0 ? firstWear : window;
  final rows = await LocalDb.withReadExecutor(
    (db) => loadBaselineDailyRows(
      executor: db,
      since: since,
      until: until,
      now: now,
    ),
  );
  return baselineMetricDays(rows, since, until);
}
