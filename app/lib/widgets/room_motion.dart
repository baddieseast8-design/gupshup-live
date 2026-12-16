import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'fx.dart';

/// The moving layer over a room background: rain, snow, stage beams,
/// shooting stars, petals, fireflies, twinkling stars or rising gold dust.
/// Particles are cheap paths on one canvas, so it stays smooth on phones.
class RoomMotion extends StatefulWidget {
  const RoomMotion({super.key, required this.effect});
  final String effect;
  @override
  State<RoomMotion> createState() => _RoomMotionState();
}

class _RoomMotionState extends State<RoomMotion> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _t = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return const SizedBox.expand();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _MotionPainter(widget.effect, _t)),
      ),
    );
  }
}

class _P {
  _P(math.Random r)
      : x = r.nextDouble(),
        y = r.nextDouble(),
        s = r.nextDouble(),
        k = r.nextDouble(),
        h = r.nextDouble();
  final double x, y, s, k, h;
}

class _MotionPainter extends CustomPainter {
  _MotionPainter(this.effect, this.t) : super(repaint: t) {
    final r = math.Random(effect.hashCode);
    ps = List.generate(_count(effect), (_) => _P(r));
  }
  final String effect;
  final ValueNotifier<double> t;
  late final List<_P> ps;

  static int _count(String e) => switch (e) {
        'rain' => 90,
        'snow' => 70,
        'twinkle' => 60,
        'petals' => 18,
        'fireflies' => 26,
        'meteors' => 40,
        'beams' => 24,
        _ => 34,
      };

  final _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final time = t.value;
    switch (effect) {
      case 'rain':
        _rain(canvas, size, time);
      case 'snow':
        _snow(canvas, size, time);
      case 'twinkle':
        _twinkle(canvas, size, time);
      case 'petals':
        _petals(canvas, size, time);
      case 'fireflies':
        _fireflies(canvas, size, time);
      case 'meteors':
        _twinkle(canvas, size, time, few: true);
        _meteors(canvas, size, time);
      case 'beams':
        _beams(canvas, size, time);
      default:
        _dust(canvas, size, time);
    }
  }

  void _rain(Canvas c, Size z, double time) {
    _paint
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final p in ps) {
      final speed = 900 + 600 * p.s;
      final len = 14 + 22 * p.s;
      final y = (p.y * (z.height + 200) + time * speed) % (z.height + 200) - 100;
      final x = p.x * (z.width + 60) - 30 - y * 0.12;
      _paint
        ..strokeWidth = 0.8 + 0.9 * p.s
        ..color = Color.fromRGBO(190, 220, 255, 0.18 + 0.32 * p.s);
      c.drawLine(Offset(x, y), Offset(x - len * 0.12, y + len), _paint);
    }
    // ripples on the street
    _paint.strokeWidth = 1;
    for (var i = 0; i < 10; i++) {
      final p = ps[i];
      final phase = (time * 0.9 + p.k) % 1.0;
      final cx = p.x * z.width;
      final cy = z.height * (0.86 + 0.12 * p.y);
      _paint.color = Color.fromRGBO(200, 225, 255, 0.35 * (1 - phase));
      c.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 6 + 34 * phase, height: 2 + 8 * phase), _paint);
    }
    // rare lightning: a soft flash over everything
    final cycle = time % 11.0;
    if (cycle > 9.6 && cycle < 9.9) {
      final a = (cycle < 9.7 ? (cycle - 9.6) * 10 : (9.9 - cycle) * 5).clamp(0.0, 1.0);
      c.drawRect(Offset.zero & z, Paint()..color = Color.fromRGBO(200, 215, 255, 0.22 * a));
    }
  }

  void _snow(Canvas c, Size z, double time) {
    _paint.style = PaintingStyle.fill;
    for (final p in ps) {
      final r = 1.2 + 3.2 * p.s;
      final speed = 30 + 60 * p.s;
      final y = (p.y * (z.height + 40) + time * speed) % (z.height + 40) - 20;
      final x = p.x * z.width + math.sin(time * (0.6 + p.k) + p.h * 6) * (10 + 18 * p.s);
      _paint.color = Color.fromRGBO(255, 255, 255, 0.45 + 0.45 * p.s);
      c.drawCircle(Offset(x, y), r, _paint);
    }
  }

  void _twinkle(Canvas c, Size z, double time, {bool few = false}) {
    _paint.style = PaintingStyle.fill;
    final n = few ? ps.length ~/ 2 : ps.length;
    for (var i = 0; i < n; i++) {
      final p = ps[i];
      final a = (0.5 + 0.5 * math.sin(time * (1.2 + 2.2 * p.k) + p.h * 20)).clamp(0.0, 1.0);
      final o = Offset(p.x * z.width, p.y * z.height * 0.75);
      final r = 0.8 + 1.6 * p.s;
      _paint.color = Color.fromRGBO(255, 255, 255, 0.15 + 0.8 * a);
      c.drawCircle(o, r, _paint);
      if (p.s > 0.7 && a > 0.6) {
        // a little four-point sparkle on the brightest ones
        final l = r * 4 * a;
        _paint
          ..strokeWidth = 0.8
          ..style = PaintingStyle.stroke;
        c.drawLine(o.translate(-l, 0), o.translate(l, 0), _paint);
        c.drawLine(o.translate(0, -l), o.translate(0, l), _paint);
        _paint.style = PaintingStyle.fill;
      }
    }
  }

  void _meteors(Canvas c, Size z, double time) {
    for (var i = 0; i < 3; i++) {
      final p = ps[ps.length - 1 - i];
      final period = 4.5 + 3 * p.k;
      final local = (time + p.h * period) % period;
      if (local > 1.1) continue;
      final f = local / 1.1;
      final start = Offset(z.width * (0.35 + 0.65 * p.x), z.height * 0.05 * (1 + 3 * p.y));
      final dir = const Offset(-0.82, 0.57);
      final dist = z.width * 0.9;
      final head = start + dir * (dist * f);
      final tail = head - dir * (120 + 80 * p.s);
      final fade = f < 0.15 ? f / 0.15 : (1 - f) / 0.85;
      final paint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.4
        ..shader = LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.95 * fade)]).createShader(Rect.fromPoints(tail, head));
      c.drawLine(tail, head, paint);
      c.drawCircle(head, 2.6, Paint()..color = Colors.white.withValues(alpha: fade));
      c.drawCircle(head, 9, Paint()..color = const Color(0xFFB9C8FF).withValues(alpha: 0.35 * fade));
    }
  }

  void _petals(Canvas c, Size z, double time) {
    for (final p in ps) {
      final speed = 40 + 50 * p.s;
      final y = (p.y * (z.height + 80) + time * speed) % (z.height + 80) - 40;
      final x = p.x * z.width + math.sin(time * (0.7 + p.k * 0.6) + p.h * 9) * 40;
      final rot = time * (0.8 + p.k * 1.4) + p.h * 10;
      final w = 9 + 7 * p.s;
      c.save();
      c.translate(x, y);
      c.rotate(rot);
      c.scale(1, 0.45 + 0.55 * math.cos(rot * 1.3).abs());
      final path = Path()
        ..moveTo(0, -w)
        ..cubicTo(w * 0.9, -w * 0.6, w * 0.7, w * 0.6, 0, w)
        ..cubicTo(-w * 0.7, w * 0.6, -w * 0.9, -w * 0.6, 0, -w);
      c.drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(colors: [Color(0xFFFF8FB5), Color(0xFFD81B60)]).createShader(Rect.fromCircle(center: Offset.zero, radius: w))
          ..color = Colors.white.withValues(alpha: 0.85),
      );
      c.restore();
    }
  }

  void _fireflies(Canvas c, Size z, double time) {
    for (final p in ps) {
      final x = p.x * z.width + math.sin(time * (0.3 + 0.4 * p.k) + p.h * 7) * 40;
      final y = z.height * (0.25 + 0.7 * p.y) + math.cos(time * (0.25 + 0.3 * p.s) + p.h * 5) * 30;
      final a = (0.5 + 0.5 * math.sin(time * (1.5 + p.k * 2) + p.h * 12)).clamp(0.0, 1.0);
      final o = Offset(x, y);
      c.drawCircle(o, 10 + 6 * p.s, Paint()..color = Color.fromRGBO(190, 255, 120, 0.12 * a));
      c.drawCircle(o, 2 + 1.4 * p.s, Paint()..color = Color.fromRGBO(230, 255, 170, 0.35 + 0.6 * a));
    }
  }

  void _beams(Canvas c, Size z, double time) {
    const colors = [Color(0xFFFF3CAA), Color(0xFF3CC8FF), Color(0xFFFFD23C), Color(0xFFA05AFF), Color(0xFF3CFFAA), Color(0xFFFF5A5A)];
    final topY = z.height * 0.06;
    for (var i = 0; i < 6; i++) {
      final x = z.width * (0.1 + i * 0.16);
      final swing = math.sin(time * (0.5 + i * 0.07) + i * 1.7) * 0.55;
      final len = z.height * 0.95;
      final end = Offset(x + math.sin(swing) * len, topY + math.cos(swing) * len);
      final spread = len * 0.16;
      final nx = math.cos(swing) * spread;
      final ny = -math.sin(swing) * spread;
      final path = Path()
        ..moveTo(x - 4, topY)
        ..lineTo(x + 4, topY)
        ..lineTo(end.dx + nx, end.dy + ny)
        ..lineTo(end.dx - nx, end.dy - ny)
        ..close();
      final pulse = 0.55 + 0.45 * math.sin(time * 2.2 + i);
      c.drawPath(
        path,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors[i].withValues(alpha: 0.42 * pulse), colors[i].withValues(alpha: 0)],
          ).createShader(Rect.fromPoints(Offset(x, topY), end)),
      );
    }
    // floating bokeh
    for (final p in ps) {
      final y = (p.y * z.height - time * (12 + 18 * p.s)) % z.height;
      final x = p.x * z.width + math.sin(time * 0.4 + p.h * 8) * 14;
      final col = colors[(p.h * colors.length).floor() % colors.length];
      final a = 0.25 + 0.25 * math.sin(time * (0.8 + p.k) + p.h * 9);
      c.drawCircle(Offset(x, y), 5 + 12 * p.s, Paint()..color = col.withValues(alpha: a.clamp(0.0, 1.0) * 0.5));
    }
  }

  void _dust(Canvas c, Size z, double time) {
    for (final p in ps) {
      final speed = 14 + 26 * p.s;
      final y = z.height - (p.y * (z.height + 40) + time * speed) % (z.height + 40) + 20;
      final x = p.x * z.width + math.sin(time * (0.4 + p.k) + p.h * 6) * 16;
      final a = 0.35 + 0.5 * (0.5 + 0.5 * math.sin(time * (1 + 2 * p.k) + p.h * 10));
      final o = Offset(x, y);
      c.drawCircle(o, 6 + 4 * p.s, Paint()..color = Color.fromRGBO(255, 200, 90, 0.10 * a));
      c.drawCircle(o, 1.2 + 1.6 * p.s, Paint()..color = Color.fromRGBO(255, 226, 150, a));
    }
  }

  @override
  bool shouldRepaint(_MotionPainter old) => old.effect != effect;
}
