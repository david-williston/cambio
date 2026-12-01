import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A soft diagonal light sweep over [child], like foil catching light
/// (technique adapted from Effectivo's ShinyText). Quiet by design: one
/// controller per instance, nothing scheduled while at rest, and nothing at
/// all when the system asks for reduced motion.
///
/// It glints once when it first appears (a list builds a bill only when it
/// scrolls into view, so that is "once per appearance"), again whenever
/// [trigger] changes, and, if [idleEvery] is set, now and then by itself.
class Glint extends StatefulWidget {
  const Glint({
    super.key,
    required this.child,
    this.trigger,
    this.onAppear = true,
    this.idleEvery,
    this.strength = 0.25,
    this.sweep = const Duration(milliseconds: 900),
  });

  final Widget child;

  /// Glint again whenever this value changes.
  final Object? trigger;

  /// Glint when first built.
  final bool onAppear;

  /// Average gap between idle glints (±15%); null for none.
  final Duration? idleEvery;

  /// Brightness of the band, 0 to 1.
  final double strength;
  final Duration sweep;

  /// Tests switch the idle glints off so no timer is left running.
  static bool idleEnabled = true;

  @override
  State<Glint> createState() => _GlintState();
}

class _GlintState extends State<Glint> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.sweep,
  );
  final _random = math.Random();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.onAppear) _c.forward(from: 0);
    _schedule();
  }

  void _schedule() {
    final every = widget.idleEvery;
    if (every == null || !Glint.idleEnabled) return;
    final ms = every.inMilliseconds * (0.85 + _random.nextDouble() * 0.3);
    _timer = Timer(Duration(milliseconds: ms.round()), () {
      if (!mounted) return;
      _c.forward(from: 0);
      _schedule();
    });
  }

  @override
  void didUpdateWidget(Glint old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        if (!_c.isAnimating) return child!;
        final t = Curves.easeInOut.transform(_c.value);
        final centre = -0.2 + 1.4 * t;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: const Alignment(-1, -0.5),
            end: const Alignment(1, 0.5),
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: widget.strength),
              Colors.white.withValues(alpha: 0),
            ],
            stops: [
              (centre - 0.12).clamp(0.0, 1.0),
              centre.clamp(0.0, 1.0),
              (centre + 0.12).clamp(0.0, 1.0),
            ],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}
