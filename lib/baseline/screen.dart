// Baseline personal build. Common actions are kept on one calm screen; the
// upstream collector and its detailed tools remain available through Settings.
import 'dart:async';
import 'package:flutter/material.dart';
import 'view.dart';
import 'lava_backdrop.dart';
import 'band_object.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'payload.dart';
import 'sync.dart';
import 'metric_detail.dart';
import 'metric_history.dart';
import 'signals_library.dart';
import 'exercise_history.dart';
import 'explore.dart';
import 'chat_handoff.dart';
import 'legal.dart';
import '../data/db.dart';
import '../coach/coach_config.dart';
import '../coach/coach_chatgpt.dart';
import '../ui2/screens/coach.dart';
import '../state/app_state.dart';
import '../ui2/profile/profile.dart';
import '../ui2/screens/home_screen.dart';
import '../ui2/onboarding/welcome.dart';
import '../ui2/ui2.dart';

class BaselineWelcome extends StatelessWidget {
  const BaselineWelcome({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: BaselineLavaBackdrop(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (c, size) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: size.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(S.x6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Image.asset(
                      'assets/baseline/brand-mark.png',
                      width: S.x12,
                      height: S.x12,
                    ),
                    const SizedBox(height: S.x4),
                    const Text(
                      baselineStandaloneBuild ? 'Baseline Band' : 'WHOOP 4.0',
                      style: B.title,
                    ),
                    const SizedBox(height: S.x3),
                    const Text('Your band. Your daily signals.', style: B.head),
                    const SizedBox(height: S.x4),
                    Center(
                      child: const SizedBox(
                        height: 220,
                        child: BaselineBandObject(),
                      ),
                    ),
                    const SizedBox(height: S.x4),
                    const Text(
                      baselineStandaloneBuild
                          ? 'Pair your band to collect heart rate, sleep and daily readings on this iPhone. No tracker account is required.'
                          : 'Pair your band to collect heart rate and saved readings. Connect Baseline once to send them to your tracker automatically.',
                      style: B.body,
                    ),
                    const SizedBox(height: S.x6),
                    BaselineButton(
                      'Pair my WHOOP',
                      primary: true,
                      onTap: () => context.read<AppState>().chooseNewUser(),
                    ),
                    const SizedBox(height: S.x2),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const WelcomeScreen(),
                        ),
                      ),
                      child: const Text(
                        'Import an existing Baseline Band backup',
                      ),
                    ),
                    const SizedBox(height: S.x3),
                    const Text('Your personal band companion', style: B.cap),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class BaselineScreen extends StatefulWidget {
  const BaselineScreen({
    super.key,
    this.connection,
    this.historyLoader,
    this.breathingNoteLoader,
  });
  final BaselineSync? connection;
  final BaselineHistoryLoader? historyLoader;
  final BaselineBreathingNoteLoader? breathingNoteLoader;
  @override
  State<BaselineScreen> createState() => _BaselineScreenState();
}

class _BaselineScreenState extends State<BaselineScreen> {
  late final sync = widget.connection ?? BaselineSync.instance;
  bool _pulling = false;
  bool _openingChat = false;
  String? _actionError;

  @override
  void initState() {
    super.initState();
    if (!sync.ready) {
      unawaited(
        sync.initialize().catchError((Object _) {
          if (mounted) {
            setState(
              () => _actionError =
                  'The connection settings could not be loaded. Band collection is independent.',
            );
          }
        }),
      );
    }
  }

  String _time(DateTime? at) {
    if (at == null) return 'Waiting for a reading';
    final m = MaterialLocalizations.of(context);
    final local = at.toLocal();
    return '${m.formatShortDate(local)} · ${m.formatTimeOfDay(TimeOfDay.fromDateTime(local))} ${local.timeZoneName}';
  }

  Future<void> _open(String address) async {
    final ok = await launchUrl(
      Uri.parse(address),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      setState(
        () => _actionError = 'The link could not be opened. Please try again.',
      );
    }
  }

  Future<void> _syncBand() async {
    if (_pulling) return;
    setState(() {
      _pulling = true;
      _actionError = null;
    });
    try {
      await context.read<AppState>().syncNow();
      await sync.refreshReadings(force: true);
      await sync.sync();
    } catch (_) {
      if (mounted) {
        setState(
          () => _actionError =
              'Band sync did not finish. Keep the phone nearby and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  Future<void> _connect() async {
    if (sync.standalone) return;
    var typedPassword = '';
    final form = GlobalKey<FormState>();
    final password = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Connect to Baseline'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Automatically send saved WHOOP heart rate and daily measurements to your private Baseline tracker. Only records dated November 30, 2026 or later are included. The band’s original timestamps are preserved.',
                ),
                const SizedBox(height: S.x4),
                TextFormField(
                  onChanged: (value) => typedPassword = value,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Baseline tracker password',
                  ),
                  validator: (text) => text == null || text.isEmpty
                      ? 'Enter your tracker password.'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(c, typedPassword);
              }
            },
            child: const Text('Connect & enable uploads'),
          ),
        ],
      ),
    );
    typedPassword = '';
    if (password != null && mounted) await sync.connect(password);
  }

  Future<void> _chat() async {
    if (_openingChat) return;
    setState(() => _openingChat = true);
    try {
      final snapshot = await _chatSnapshot();
      if (!mounted) return;
      final confirmed = await confirmBaselineGptReview(
        context,
        snapshot: snapshot,
      );
      if (!confirmed || !mounted) return;
      final config = context.read<CoachConfig>();
      await config.refreshKeyOnResume();
      if (!mounted) return;
      if (!config.usesChatGpt ||
          !config.configured ||
          !baselineIsGptTextModel(config.model)) {
        await config.chatgpt.load(trusted: true);
      }
      if (!mounted) return;
      if (!config.chatgpt.sharing) {
        if (!await confirmChatGptTerms(context) || !mounted) return;
        try {
          await config.chatgpt.signIn(
            (uri) => launchUrl(uri, mode: LaunchMode.inAppBrowserView),
          );
        } finally {
          try {
            await closeInAppWebView();
          } catch (_) {
            /* Browser may already be closed. */
          }
        }
        if (!config.chatgpt.sharing) {
          throw ChatGptException(
            'Allow ChatGPT plan access to use GPT in this app.',
          );
        }
      }
      if (!mounted) return;
      if (!config.usesChatGpt ||
          !config.configured ||
          !baselineIsGptTextModel(config.model)) {
        final model = baselineDefaultGptModel(
          await config.chatgpt.listModels(),
          saved: config.savedModel,
        );
        if (model == null) {
          throw ChatGptException(
            'Your ChatGPT account is not currently offering an eligible GPT chat model. Try reconnecting ChatGPT.',
          );
        }
        await config.save(useChatGpt: true, useApple: false, model: model);
      }
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => CoachScreen(initialMessage: snapshot.text),
        ),
      );
    } catch (error) {
      if (mounted) {
        final message = error is ChatGptException
            ? error.message
            : 'The GPT conversation could not be opened. Try again or reconnect ChatGPT in Settings.';
        setState(() => _actionError = message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
        );
      }
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  Future<BaselineChatSnapshot> _chatSnapshot() async {
    final app = context.read<AppState>();
    final history =
        await (widget.historyLoader?.call() ??
            loadBaselineMetricHistory(
              trackingStart: sync.trackingStart,
              days: 14,
            ));
    final primaryHr =
        app.liveHrDeviceId == null ||
        app.liveHrDeviceId == LocalDb.kPrimaryDeviceId;
    final hr = primaryHr ? app.liveHr : null;
    return BaselineChatSnapshot(
      generatedAt: DateTime.now(),
      trackingStart: sync.trackingStart,
      bandConnected: app.device.connection == 'connected',
      signalsDate: sync.dailyDate,
      signals: sync.currentDailyValues,
      signalsSource: 'band',
      sleepBreathingEstimate: sync.currentSleepBreathingEstimate,
      heartRate: hr,
      heartRateAt: hr == null || app.device.liveHrAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(app.device.liveHrAt!),
      batteryPercent: app.device.batteryPct,
      charging: app.device.charging,
      storedAt: app.lastRecordAt ?? sync.latestStored,
      receivedAt: app.lastDataAt,
      uploadedAt: sync.lastUpload,
      standalone: sync.standalone,
      history: [
        for (final day in history)
          BaselineChatDay(
            date: day.date,
            signals: day.signals,
            source: 'band',
            algorithmVersion: day.algorithmVersion,
          ),
      ],
    );
  }

  Future<void> _shareSummary() async {
    try {
      final snapshot = await _chatSnapshot();
      if (!mounted) return;
      await showBaselineChatHandoff(
        context,
        snapshot: snapshot,
        savedConversationUrl: sync.chatUrl,
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _actionError =
              'Your WHOOP summary could not be prepared. Try again; no data was shared.',
        );
      }
    }
  }

  void _openMetric(BaselineMetric metric, {String? date}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BaselineMetricDetail(
            metric: metric,
            trackingStart: sync.trackingStart,
            loader: widget.historyLoader,
            initialDate: date,
            breathingNoteLoader: widget.breathingNoteLoader,
            sleepBlocks: sync.currentSleepBlocks,
          ),
        ),
      );

  Future<void> _settings() async {
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: sheetMotion(context),
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(S.x6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sync.standalone ? 'Your band' : 'Your connections',
                  style: B.title,
                ),
                const SizedBox(height: S.x4),
                Text(
                  sync.standalone
                      ? 'Your readings are stored on this iPhone. No Baseline tracker account is needed.'
                      : sync.connected
                      ? 'Baseline is connected. Saved readings upload automatically.'
                      : 'Connect Baseline to enable automatic uploads.',
                  style: B.body,
                ),
                if (!sync.standalone && sync.expiresAt != null)
                  Text(
                    'Connection expires: ${_time(DateTime.tryParse(sync.expiresAt!))}',
                    style: B.cap,
                  ),
                const SizedBox(height: S.x4),
                if (sync.connected)
                  ListTile(
                    title: const Text('Disconnect Baseline'),
                    subtitle: const Text(
                      'Pause uploads; keep saved band readings',
                    ),
                    onTap: sync.busy
                        ? null
                        : () async {
                            Navigator.pop(c);
                            await sync.disconnect();
                          },
                  ),
                ListTile(
                  title: const Text('Advanced AI setup'),
                  subtitle: const Text(
                    'Optional provider and model settings for later',
                  ),
                  trailing: const BaselineGlyph('chevron'),
                  onTap: () {
                    Navigator.pop(c);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CoachSetup(),
                      ),
                    );
                  },
                ),
                ListTile(
                  title: const Text('Share WHOOP summary'),
                  subtitle: const Text(
                    'Review and export your current readings',
                  ),
                  trailing: const BaselineGlyph('chevron'),
                  onTap: () {
                    Navigator.pop(c);
                    unawaited(_shareSummary());
                  },
                ),
                ListTile(
                  title: const Text('Band settings'),
                  trailing: const BaselineGlyph('chevron'),
                  onTap: () {
                    Navigator.pop(c);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ProfileHome(),
                      ),
                    );
                  },
                ),
                if (sync.standalone)
                  ListTile(
                    title: const Text('Privacy and source'),
                    trailing: const BaselineGlyph('chevron'),
                    onTap: () {
                      Navigator.pop(c);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const BaselineLegalScreen(),
                        ),
                      );
                    },
                  ),
                ListTile(
                  title: const Text('Advanced band details'),
                  trailing: const BaselineGlyph('chevron'),
                  onTap: () {
                    Navigator.pop(c);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const Scaffold(body: SafeArea(child: HomeScreen())),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return ListenableBuilder(
      listenable: sync,
      builder: (c, _) => BaselineView(
        standalone: sync.standalone,
        data: BaselineViewData(
          heartRate: app.liveHr,
          heartRateAt: app.device.liveHrAt == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(app.device.liveHrAt!),
          battery: app.device.batteryPct?.round(),
          charging: app.device.charging,
          bandConnected: app.device.connection == 'connected',
          chargingEventAt: app.device.chargingTs == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
                  app.device.chargingTs! * 1000,
                  isUtc: true,
                ),
          signals: sync.currentDailyValues,
          absenceSummaries: sync.currentDailyAbsenceSummaries,
          sleepBreathingEstimate: sync.currentSleepBreathingEstimate,
          sleepBlocks: sync.currentSleepBlocks,
          historyDays: sync.historyDays,
          historyReady: sync.readingsLoaded,
          historyError: sync.readingsError,
          bandStatus: app.status,
          storedAt: app.lastRecordAt ?? sync.latestStored,
          receivedAt: app.lastDataAt,
          uploadedAt: sync.lastUpload,
          trackingStart: sync.trackingStart,
          linked: sync.connected,
          busy: sync.busy || _pulling,
          queued: sync.queued,
          error: sync.error ?? sync.readingsError ?? _actionError,
        ),
        onConnect: _connect,
        onSync: _syncBand,
        onSettings: _settings,
        onMetrics: () => _openMetric(BaselineMetric.sleep),
        onAllSignals: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                BaselineSignalsLibrary(trackingStart: sync.trackingStart),
          ),
        ),
        onMetric: _openMetric,
        onDayMetric: (metric, date) => _openMetric(metric, date: date),
        onHistoryRefresh: () => unawaited(sync.refreshReadings(force: true)),
        onExerciseHistory: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                BaselineExerciseHistory(trackingStart: sync.trackingStart),
          ),
        ),
        onExplore: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BaselineExplore(trackingStart: sync.trackingStart),
          ),
        ),
        onTracker: () => _open(baselineOrigin),
        onChat: _chat,
        chatOpening: _openingChat,
      ),
    );
  }
}
