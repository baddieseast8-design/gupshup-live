import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';

/// True when the phone asks for reduced motion.
bool reduceMotion(BuildContext context) => MediaQuery.maybeOf(context)?.disableAnimations ?? false;

/// Ripples that spread out from an avatar while the person is talking.
class SpeakingAura extends StatefulWidget {
  const SpeakingAura({super.key, required this.active, required this.size, required this.child, this.color = AppColors.firozi});
  final bool active;
  final double size;
  final Widget child;
  final Color color;
  @override
  State<SpeakingAura> createState() => _SpeakingAuraState();
}

class _SpeakingAuraState extends State<SpeakingAura> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didUpdateWidget(covariant SpeakingAura old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  void _sync() {
    if (widget.active && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.active && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outer = widget.size * 1.45;
    return SizedBox(
      width: outer,
      height: outer,
      child: Stack(alignment: Alignment.center, children: [
        if (widget.active)
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(size: Size(outer, outer), painter: _AuraPainter(_c.value, widget.color, widget.size / 2)),
          ),
        widget.child,
      ]),
    );
  }
}

/// Colourful voice waves: rainbow rings that ripple out while someone talks,
/// a soft glow behind them and little sparks riding the outer ring.
class _AuraPainter extends CustomPainter {
  _AuraPainter(this.t, this.color, this.r0);
  final double t;
  final Color color;
  final double r0;
  static const _mix = [Color(0xFFFF4FA3), Color(0xFF38E1FF), Color(0xFFFFD23C), Color(0xFF9B6CFF)];
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final maxR = size.width / 2;
    final glow = Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: 0.55), color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: maxR));
    canvas.drawCircle(c, maxR, glow);
    final colors = [color, ..._mix, color];
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      final r = r0 + (maxR - r0) * p;
      final rect = Rect.fromCircle(center: c, radius: r);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2 * (1 - p) + 0.8
        ..shader = SweepGradient(colors: colors, transform: GradientRotation(t * 6.283 + i * 2.1)).createShader(rect)
        ..color = Colors.white.withValues(alpha: 1 - p);
      canvas.saveLayer(rect.inflate(4), Paint()..color = Colors.white.withValues(alpha: (1 - p) * 0.95));
      canvas.drawCircle(c, r, paint);
      canvas.restore();
    }
    // sparks orbiting on the outer edge
    final spark = Paint();
    for (var k = 0; k < 4; k++) {
      final a = t * 6.283 * (k.isEven ? 1 : -1) + k * 1.57;
      final rr = r0 + (maxR - r0) * 0.72;
      final o = c + Offset(rr * math.cos(a), rr * math.sin(a));
      spark.color = _mix[k].withValues(alpha: 0.9);
      canvas.drawCircle(o, 2.2, spark);
      spark.color = _mix[k].withValues(alpha: 0.25);
      canvas.drawCircle(o, 5, spark);
    }
  }

  @override
  bool shouldRepaint(_AuraPainter old) => old.t != t || old.color != color;
}

/// Colours of each SVIP tier frame (1..8). Queen uses rose and gold.
const svipFrameColors = <List<Color>>[
  [Color(0xFFB07A45), Color(0xFFF6D7A7)],
  [Color(0xFF1F9C8E), Color(0xFFA8F0E6)],
  [Color(0xFF239B57), Color(0xFFB6F5C9)],
  [Color(0xFF2A97D4), Color(0xFFBDE6FF)],
  [Color(0xFF3557E0), Color(0xFFC2CEFF)],
  [Color(0xFF8E45E0), Color(0xFFE6C9FF)],
  [Color(0xFFE35A22), Color(0xFFFFD29E)],
  [Color(0xFFD3203A), Color(0xFFFFD86B)],
];
const queenFrameColors = [AppColors.mehndi, AppColors.zari];

/// Turning metallic ring around the avatar of an SVIP or Queen user.
class SvipFrame extends StatefulWidget {
  const SvipFrame({super.key, required this.level, required this.size, required this.child, this.queen = false});
  final int level;
  final double size;
  final Widget child;
  final bool queen;
  @override
  State<SvipFrame> createState() => _SvipFrameState();
}

class _SvipFrameState extends State<SvipFrame> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.level <= 0 && !widget.queen) return widget.child;
    final colors = widget.queen ? queenFrameColors : svipFrameColors[(widget.level - 1).clamp(0, 7)];
    final still = reduceMotion(context);
    return SizedBox(
      width: widget.size + 8,
      height: widget.size + 8,
      child: Stack(alignment: Alignment.center, children: [
        AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Transform.rotate(
            angle: still ? 0 : _c.value * 2 * math.pi,
            child: Container(
              width: widget.size + 8,
              height: widget.size + 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(colors: [colors[0], colors[1], colors[0], colors[1], colors[0]]),
              ),
            ),
          ),
        ),
        widget.child,
        Positioned(
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(color: colors[0], borderRadius: BorderRadius.circular(6), border: Border.all(color: colors[1], width: 1)),
            child: Text(widget.queen ? 'Queen' : 'SVIP${widget.level}', style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: Colors.white, height: 1.2)),
          ),
        ),
      ]),
    );
  }
}

/// Shrinks slightly while pressed, so taps feel physical.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, required this.onTap, this.scale = 0.95});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(scale: _down ? widget.scale : 1, duration: const Duration(milliseconds: 110), curve: Curves.easeOut, child: widget.child),
    );
  }
}

/// Grey placeholder with a light sweep, shown while content loads.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.width, required this.height, this.radius = 16});
  final double width;
  final double height;
  final double radius;
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final x = -1.5 + 3 * _c.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(x - 1, 0),
              end: Alignment(x + 1, 0),
              colors: const [AppColors.surface, AppColors.raised, AppColors.surface],
            ),
          ),
        );
      },
    );
  }
}

/// Small bouncing bars that show a room is live.
class LiveBars extends StatefulWidget {
  const LiveBars({super.key, this.color = AppColors.firozi, this.height = 12});
  final Color color;
  final double height;
  @override
  State<LiveBars> createState() => _LiveBarsState();
}

class _LiveBarsState extends State<LiveBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 3; i++)
          Container(
            margin: const EdgeInsets.only(right: 2),
            width: 3,
            height: widget.height * (still ? 0.7 : (0.35 + 0.65 * (0.5 + 0.5 * math.sin((_c.value + i * 0.33) * 2 * math.pi)))),
            decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2)),
          ),
      ]),
    );
  }
}

/// Radial burst of sparks used behind big gifts.
class BurstPainter extends CustomPainter {
  BurstPainter(this.t, this.color);
  final double t;
  final Color color;
  static final _rand = math.Random(7);
  static final _angles = List.generate(28, (_) => _rand.nextDouble() * 2 * math.pi);
  static final _speeds = List.generate(28, (_) => 0.55 + _rand.nextDouble() * 0.45);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final maxR = size.shortestSide * 0.55;
    final glow = Paint()
      ..shader = RadialGradient(colors: [color.withAlpha((140 * (1 - t)).round()), Colors.transparent]).createShader(Rect.fromCircle(center: c, radius: maxR * (0.4 + t)));
    canvas.drawCircle(c, maxR * (0.4 + t), glow);
    for (var i = 0; i < _angles.length; i++) {
      final d = maxR * t * _speeds[i];
      final p = c + Offset(math.cos(_angles[i]), math.sin(_angles[i])) * d;
      final paint = Paint()..color = (i.isEven ? color : AppColors.ivory).withAlpha((255 * (1 - t)).round());
      canvas.drawCircle(p, 3.5 * (1 - t) + 1, paint);
    }
  }

  @override
  bool shouldRepaint(BurstPainter old) => old.t != t;
}
