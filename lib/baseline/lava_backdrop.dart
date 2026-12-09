import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<ui.FragmentProgram>? _program;
ui.FragmentProgram? _loadedProgram;
ui.Image? _atmosphere;
Future<ui.FragmentProgram> loadBaselineLavaProgram() => _program ??= () async {
  final data = await rootBundle.load('assets/baseline/overview-atmosphere.png');
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  final frame = await codec.getNextFrame();
  codec.dispose();
  _atmosphere = frame.image;
  final program = await ui.FragmentProgram.fromAsset(
    'shaders/baseline_lava.frag',
  );
  _loadedProgram = program;
  return program;
}();

/// Lets static previews freeze decorative motion without changing live UI.
class BaselineMotionScope extends InheritedWidget {
  const BaselineMotionScope({
    super.key,
    required this.enabled,
    required super.child,
  });
  final bool enabled;
  static bool enabledOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BaselineMotionScope>()
          ?.enabled ??
      true;
  @override
  bool updateShouldNotify(BaselineMotionScope oldWidget) =>
      oldWidget.enabled != enabled;
}

enum BaselineLavaTone { blue, rose }

/// The original still atmosphere, gently flowing on pages and action surfaces.
/// Its shader
/// repaints independently of text, charts, touch targets, and the band model.
class BaselineLavaBackdrop extends StatefulWidget {
  const BaselineLavaBackdrop({
    super.key,
    required this.child,
    this.surface = false,
    this.tone = BaselineLavaTone.blue,
  });
  final Widget child;
  final bool surface;
  final BaselineLavaTone tone;
  @override
  State<BaselineLavaBackdrop> createState() => _BaselineLavaBackdropState();
}

class _BaselineLavaBackdropState extends State<BaselineLavaBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  ui.FragmentShader? _shader;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    final loaded = _loadedProgram;
    if (loaded != null) {
      _shader = loaded.fragmentShader();
    } else {
      loadBaselineLavaProgram()
          .then((program) {
            if (!mounted) return;
            setState(() => _shader = program.fragmentShader());
          })
          .catchError((Object error) {
            debugPrint('Lava shader unavailable: $error');
          });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMotion();
  }

  void _updateMotion() {
    if (!mounted) return;
    final animate =
        _foreground &&
        BaselineMotionScope.enabledOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (animate) {
      if (!_motion.isAnimating) _motion.repeat();
    } else {
      _motion.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updateMotion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              key: const ValueKey('lava-atmosphere'),
              child: CustomPaint(
                painter: _LavaPainter(
                  _motion,
                  _shader,
                  widget.surface,
                  widget.tone,
                ),
              ),
            ),
          ),
        ),
      ),
      widget.child,
    ],
  );
}

class _LavaPainter extends CustomPainter {
  _LavaPainter(this.motion, this.shader, this.surface, this.tone)
    : super(repaint: motion);
  final Animation<double> motion;
  final ui.FragmentShader? shader;
  final bool surface;
  final BaselineLavaTone tone;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final effect = shader;
    final image = _atmosphere;
    if (effect != null && image != null) {
      effect
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, motion.value * math.pi * 2)
        ..setFloat(3, surface ? 1 : 0)
        ..setFloat(4, tone == BaselineLavaTone.rose ? 1 : 0)
        ..setFloat(5, image.width.toDouble())
        ..setFloat(6, image.height.toDouble())
        ..setImageSampler(0, image);
      canvas.drawRect(Offset.zero & size, Paint()..shader = effect);
      return;
    }
    // A light first frame while the GPU program loads. Unsupported renderers
    // keep the same legible palette rather than an empty or flashing surface.
    canvas.drawColor(
      surface ? const Color(0xFF254A7A) : const Color(0xFFF7F8FC),
      BlendMode.src,
    );
  }

  @override
  bool shouldRepaint(covariant _LavaPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.shader != shader ||
      oldDelegate.surface != surface ||
      oldDelegate.tone != tone;
}
