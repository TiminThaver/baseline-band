import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart';

/// The iPhone surface uses UIKit's real Liquid Glass material. Flutter keeps
/// ownership of the visible buttons, hit testing, and accessibility labels.
class BaselineLiquidGlassDock extends StatefulWidget {
  const BaselineLiquidGlassDock({
    super.key,
    required this.selectedIndex,
    required this.child,
    this.itemCount = 3,
  });

  final int selectedIndex;
  final Widget child;
  final int itemCount;

  @override
  State<BaselineLiquidGlassDock> createState() =>
      _BaselineLiquidGlassDockState();
}

class _BaselineLiquidGlassDockState extends State<BaselineLiquidGlassDock> {
  bool _nativeFailed = false;

  Future<void> _created(int id) async {
    try {
      final ready = await MethodChannel(
        'baseline/liquid-glass/$id',
      ).invokeMethod<bool>('isReady');
      if (ready != true && mounted) setState(() => _nativeFailed = true);
    } catch (_) {
      if (mounted) setState(() => _nativeFailed = true);
    }
  }

  Widget _surface() {
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        !_nativeFailed) {
      return UiKitView(
        viewType: 'baseline/liquid-glass',
        onPlatformViewCreated: _created,
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x99FFFFFF), Color(0x3DEAF0FC)],
            ),
            border: Border.all(color: const Color(0xC9FFFFFF)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // This personal build's owner explicitly requested motion even when the
    // system's Reduce Motion preference is enabled.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14627B9E),
              blurRadius: 22,
              offset: Offset(0, 9),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(child: IgnorePointer(child: _surface())),
            ),
            Positioned.fill(
              left: 6,
              right: 6,
              top: 6,
              bottom: 6,
              child: IgnorePointer(
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 360),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment(
                    2 * widget.selectedIndex / (widget.itemCount - 1) - 1,
                    0,
                  ),
                  child: FractionallySizedBox(
                    widthFactor: 1 / widget.itemCount,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xF5FFFFFF), Color(0xC2FFFFFF)],
                        ),
                        border: Border.all(color: const Color(0xB8FFFFFF)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0F5277A7),
                            blurRadius: 5,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Material(
                type: MaterialType.transparency,
                child: widget.child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
