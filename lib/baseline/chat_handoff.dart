// A reviewable, local WHOOP snapshot. Sharing uses the iOS share sheet; opening
// a saved chat alone does not import this text or submit a ChatGPT message.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/day_label.dart';
import '../ui2/theme.dart';
import 'sleep_breathing_summary.dart';
import 'lava_backdrop.dart';

bool baselineIsGptTextModel(String slug) =>
    RegExp(r'^(?:chat)?gpt-\d').hasMatch(slug) &&
    !RegExp(
      r'image|audio|realtime|transcrib|embedding|codex|search',
    ).hasMatch(slug);

/// Only choose a GPT model actually offered by this signed-in account. Keep an
/// eligible saved choice; otherwise use the server's first text-model choice.
String? baselineDefaultGptModel(Iterable<String> offered, {String? saved}) {
  final permitted = offered.where(baselineIsGptTextModel).toList();
  if (saved != null && permitted.contains(saved)) return saved;
  return permitted.isEmpty ? null : permitted.first;
}

class BaselineChatDay {
  BaselineChatDay({
    required this.date,
    required Map<String, num> signals,
    required this.source,
    this.algorithmVersion,
  }) : signals = Map.unmodifiable(signals);

  /// Local observation date, YYYY-MM-DD; not an invented observation instant.
  final String date;
  final Map<String, num> signals;
  final String source;
  final int? algorithmVersion;
}

class BaselineChatSnapshot {
  BaselineChatSnapshot({
    required this.generatedAt,
    required this.trackingStart,
    required this.bandConnected,
    required this.signalsDate,
    required Map<String, num> signals,
    required this.signalsSource,
    this.heartRate,
    this.heartRateAt,
    this.batteryPercent,
    this.charging,
    this.storedAt,
    this.receivedAt,
    this.uploadedAt,
    this.standalone = false,
    this.sleepBreathingEstimate,
    Iterable<BaselineChatDay> history = const [],
  }) : signals = Map.unmodifiable(signals),
       history = List.unmodifiable(history);

  final DateTime generatedAt, trackingStart;
  final bool bandConnected;
  final String? signalsDate, signalsSource;
  final Map<String, num> signals;
  final int? heartRate;
  final DateTime? heartRateAt;
  final num? batteryPercent;
  final bool? charging;
  final DateTime? storedAt, receivedAt, uploadedAt;
  final bool standalone;
  final List<BaselineChatDay> history;
  final BaselineSleepBreathingEstimate? sleepBreathingEstimate;

  String get text {
    final today = dayLabelOf(generatedAt);
    final firstWear = dayLabelOf(trackingStart);
    final date = DateTime.parse(today);
    // Calendar labels, not 13*24 elapsed hours across a daylight-saving change.
    final windowStart = dayLabelOf(
      DateTime(date.year, date.month, date.day - 13),
    );
    final current =
        signalsDate == today &&
            signalsSource == 'band' &&
            today.compareTo(firstWear) >= 0
        ? signals
        : const <String, num>{};
    final days = <String, BaselineChatDay>{};
    for (final row in history) {
      if (!_validDay(row.date) ||
          row.source != 'band' ||
          row.date.compareTo(windowStart) < 0 ||
          row.date.compareTo(firstWear) < 0 ||
          row.date.compareTo(today) > 0) {
        continue;
      }
      final old = days[row.date];
      if (old == null ||
          (row.algorithmVersion ?? -1) >= (old.algorithmVersion ?? -1)) {
        days[row.date] = row;
      }
    }
    final ordered = days.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final battery = batteryPercent;
    final validBattery =
        battery != null && battery.isFinite && battery >= 0 && battery <= 100;
    final hr = heartRate;
    final validHr = hr != null && hr >= 20 && hr <= 260;
    final sleepEstimate = sleepBreathingEstimate;
    final showSleepEstimate =
        signalsDate == today &&
        signalsSource == 'band' &&
        today.compareTo(firstWear) >= 0 &&
        current['respiratory_rate'] == null &&
        sleepEstimate != null &&
        sleepEstimate.date == today &&
        sleepEstimate.medianBrpm.isFinite &&
        sleepEstimate.medianBrpm >= 6 &&
        sleepEstimate.medianBrpm <= 30 &&
        sleepEstimate.sampleCount > 0;
    return [
      'Please review this WHOOP snapshot with me. Describe patterns and data gaps; '
          'do not invent missing measurements or infer a diagnosis from these readings. '
          'This is a read-only review; do not change any records.',
      '',
      'WHOOP / Baseline Band snapshot',
      'Prepared: ${_instant(generatedAt)}',
      'Phone-local day: $today (${generatedAt.toLocal().timeZoneName})',
      'Band connection: ${bandConnected ? 'connected' : 'not connected'}',
      'Latest reported HR: ${validHr ? '$hr bpm' : 'not available'}',
      'HR observation time: ${_instant(heartRateAt)}',
      'Band battery: ${validBattery ? '${_number(battery)}%' : 'not available'}',
      '${bandConnected ? 'Charging' : 'Last reported charging'}: '
          '${charging == null
              ? 'not available'
              : charging!
              ? 'yes'
              : 'no'}',
      '',
      'Current daily signals — $today',
      ..._signalLines(current),
      if (showSleepEstimate) ...[
        'Sleep-window breathing estimate (descriptive median): ${_number(sleepEstimate.medianBrpm)} breaths/min from ${sleepEstimate.sampleCount} accepted estimates during detected sleep.',
        'This is not a validated whole-night reading. Estimate count does not establish accuracy or minutes of coverage; windows can overlap. The canonical overnight respiratory rate remains unavailable.',
        'Accepted estimate endpoints: ${_instant(DateTime.fromMillisecondsSinceEpoch(sleepEstimate.firstWindowEndSec * 1000))} through ${_instant(DateTime.fromMillisecondsSinceEpoch(sleepEstimate.lastWindowEndSec * 1000))}.',
      ],
      if (signalsDate != null && signalsDate != today)
        'Cached daily date $signalsDate is not today and was not substituted.',
      if (signalsSource != 'band')
        'Current daily provenance is not verified as band data; values withheld.',
      '',
      'Original latest stored observation: ${_instant(storedAt)}',
      'Phone last received band data: ${_instant(receivedAt)}',
      if (!standalone)
        'Last confirmed Baseline upload: ${_instant(uploadedAt)}',
      '',
      'Daily history — $windowStart through $today (14 local calendar days)',
      if (standalone)
        'Only band-derived rows in this app’s tracking window from $firstWear onward are included. Missing days are not filled.'
      else
        'Only band-derived rows from $firstWear onward are included. Older band '
            'records are not attributed to this wearer. Missing days are not filled.',
      standalone
          ? 'Apply the same app tracking window to additional data queries.'
          : 'Apply that same first-wear cutoff to any additional data queries.',
      'Daily dates have no exact observation time. All timestamps above retain '
          'their own meaning; receipt/upload time is not measurement time.',
      if (ordered.isEmpty) 'No eligible daily history is available.',
      for (final row in ordered) ...[
        '',
        '${row.date} — source: band${row.algorithmVersion == null ? '' : '; algorithm ${row.algorithmVersion}'}',
        ..._signalLines(row.signals),
      ],
    ].join('\n');
  }
}

const _signals = <String, (String, String, num, num)>{
  'skin_temperature_deviation': (
    'Skin temperature (relative overnight trend, not °C)',
    'SD from personal baseline',
    -1000,
    1000,
  ),
  'stress_score': ('Stress (overnight estimate)', '/ 100', 0, 100),
  'steps': ('Steps (recorded pedometer coverage)', 'steps', 0, 200000),
  'active_calories': ('Active energy (estimate)', 'kcal', 0, 20000),
  'sleep_duration': ('Sleep duration', 'minutes', 0, 1440),
  'hrv_rmssd': ('HRV (RMSSD)', 'ms', 0, 1000),
  'resting_heart_rate': ('Resting heart rate', 'bpm', 20, 180),
  'respiratory_rate': ('Respiratory rate', 'breaths/min', 2, 80),
  'recovery_score': ('Recovery (estimate, not WHOOP score)', '/ 100', 0, 100),
  'strain_score': ('Strain (estimate, not WHOOP score)', '/ 21', 0, 21),
};

Iterable<String> _signalLines(Map<String, num> values) sync* {
  for (final entry in _signals.entries) {
    final value = values[entry.key];
    final spec = entry.value;
    final valid =
        value != null && value.isFinite && value >= spec.$3 && value <= spec.$4;
    yield '${spec.$1}: ${valid ? '${_number(value)} ${spec.$2}' : 'not available'}';
  }
}

String _number(num n) =>
    n.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
String _instant(DateTime? at) =>
    at == null ? 'not available' : at.toUtc().toIso8601String();
bool _validDay(String day) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) return false;
  final parsed = DateTime.tryParse('${day}T00:00:00Z');
  return parsed != null && parsed.toIso8601String().startsWith('${day}T');
}

/// A bookmark is only a destination. No measurements or credentials enter a URL.
Uri baselineChatDestination(String? savedConversationUrl) {
  final uri = Uri.tryParse(savedConversationUrl ?? '');
  final parts = uri?.pathSegments ?? const <String>[];
  if (uri?.scheme == 'https' &&
      uri?.host == 'chatgpt.com' &&
      uri!.userInfo.isEmpty &&
      uri.port == 443 &&
      parts.length == 2 &&
      parts.first == 'c' &&
      RegExp(r'^[A-Za-z0-9-]+$').hasMatch(parts[1])) {
    return Uri.https('chatgpt.com', '/c/${parts[1]}');
  }
  return Uri.https('chatgpt.com', '/');
}

/// Reviewing this local preview never starts a model request or sign-in.
Future<bool> confirmBaselineGptReview(
  BuildContext context, {
  required BaselineChatSnapshot snapshot,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Review with GPT'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Nothing has been sent. Start a conversation when you are ready to share this WHOOP summary with GPT.',
                ),
                const SizedBox(height: 16),
                SelectableText(snapshot.text),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Send summary & start chat'),
          ),
        ],
      ),
    ) ??
    false;

Future<void> showBaselineChatHandoff(
  BuildContext context, {
  required BaselineChatSnapshot snapshot,
  String? savedConversationUrl,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ChatHandoffDialog(
    text: snapshot.text,
    destination: baselineChatDestination(savedConversationUrl),
  ),
);

class _ChatHandoffDialog extends StatefulWidget {
  const _ChatHandoffDialog({required this.text, required this.destination});
  final String text;
  final Uri destination;
  @override
  State<_ChatHandoffDialog> createState() => _ChatHandoffDialogState();
}

class _ChatHandoffDialogState extends State<_ChatHandoffDialog> {
  bool _busy = false;
  String? _message;

  Future<void> _share() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 1, 1);
    try {
      final result = await Share.share(
        widget.text,
        subject: 'WHOOP summary for ChatGPT',
        sharePositionOrigin: origin,
      );
      if (mounted && result.status != ShareResultStatus.dismissed) {
        setState(
          () => _message = result.status == ShareResultStatus.success
              ? 'Share action finished. If you chose ChatGPT, review and send the summary there.'
              : 'The system did not confirm a destination. You can use Copy & open below.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'The share sheet could not open. Use Copy & open below, then paste into ChatGPT.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyAndOpen() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Clipboard.setData(ClipboardData(text: widget.text));
      final opened = await launchUrl(
        widget.destination,
        mode: LaunchMode.externalApplication,
      );
      if (mounted) {
        setState(
          () => _message = opened
              ? 'Summary copied. Paste it into ChatGPT and send when ready.'
              : 'Summary copied, but ChatGPT could not open. Open it yourself and paste the summary.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Could not finish Copy & open. The summary remains available above.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: B.clear,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: B.glass,
          borderRadius: BorderRadius.circular(B.radius),
          border: Border.all(color: B.white),
          boxShadow: const [
            BoxShadow(color: B.shadow, blurRadius: 24, offset: Offset(0, 10)),
          ],
        ),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Your WHOOP context for GPT', style: B.brand),
                    const SizedBox(height: 12),
                    const Text(
                      'Share this summary and choose ChatGPT if it appears. Or use Copy & open, then paste into your chat. You choose when to send.',
                      style: B.body,
                    ),
                    const SizedBox(height: 18),
                    SelectableText(
                      widget.text,
                      style: B.body.copyWith(color: B.ink),
                    ),
                  ],
                ),
              ),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 8,
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _message!,
                    key: const ValueKey('chat-handoff-message'),
                    style: B.cap.copyWith(color: B.ink),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: BaselineLavaBackdrop(
                      surface: true,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: B.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                        ),
                        onPressed: _busy ? null : _share,
                        child: Text(
                          'Share WHOOP summary',
                          textAlign: TextAlign.center,
                          style: B.head.copyWith(color: B.white),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _busy ? null : _copyAndOpen,
                    child: Text(
                      'Copy summary & open ChatGPT',
                      textAlign: TextAlign.center,
                      style: B.body.copyWith(
                        color: B.blueInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    child: const Text('Close', style: B.cap),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
