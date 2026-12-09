import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Real, bundled USDZ geometry on iPhone. The personal-build owner explicitly
/// requested this intro always play, including when Reduce Motion is enabled.
/// It stops when backgrounded so a decorative GPU view cannot affect collection.
class BaselineBandObject extends StatefulWidget {
  const BaselineBandObject({super.key, this.charging = false});
  final bool charging;
  @override
  State<BaselineBandObject> createState() => _BaselineBandObjectState();
}

class _BaselineBandObjectState extends State<BaselineBandObject>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AnimationController _chargePulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  void _updateCharging() {
    final animate =
        widget.charging &&
        _active &&
        !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (animate && !_chargePulse.isAnimating) {
      _chargePulse.repeat(reverse: true);
    } else if (!animate) {
      _chargePulse.stop();
      _chargePulse.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateCharging();
  }

  @override
  void didUpdateWidget(covariant BaselineBandObject oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateCharging();
  }

  MethodChannel? _channel;
  bool _failed = false;
  bool _active =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _chargePulse.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final already = _active;
      setState(() => _active = true);
      _updateCharging();
      if (already) unawaited(_spin());
    } else {
      _channel = null;
      setState(() => _active = false);
      _updateCharging();
    }
  }

  Future<void> _created(int id) async {
    final channel = MethodChannel('baseline/band3d/$id');
    _channel = channel;
    try {
      final ready = await channel.invokeMethod<bool>('isReady');
      if (ready != true && mounted && identical(_channel, channel)) {
        setState(() => _failed = true);
      }
    } catch (_) {
      if (mounted && identical(_channel, channel)) {
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _spin() async {
    try {
      await _channel?.invokeMethod<void>('spin');
    } catch (_) {
      /* View may have left the screen. */
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_active) return const SizedBox.expand();
    final band = _buildBand(context);
    if (!widget.charging) return band;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _chargePulse,
            builder: (context, _) => DecoratedBox(
              key: const ValueKey('band-charging-glow'),
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  radius: 0.55 + 0.06 * _chargePulse.value,
                  colors: [
                    const Color(
                      0xFF8EBDED,
                    ).withValues(alpha: 0.13 + 0.16 * _chargePulse.value),
                    const Color(0x008EBDED),
                  ],
                ),
              ),
            ),
          ),
        ),
        band,
      ],
    );
  }

  Widget _buildBand(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS || _failed) {
      return Image.asset(
        'assets/baseline/band-hero.png',
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      );
    }
    return Semantics(
      label: '3D WHOOP band. Tap to spin.',
      button: true,
      onTap: _spin,
      child: GestureDetector(
        onTap: _spin,
        behavior: HitTestBehavior.opaque,
        child: IgnorePointer(
          child: UiKitView(
            viewType: 'baseline/band3d',
            onPlatformViewCreated: _created,
          ),
        ),
      ),
    );
  }
}
