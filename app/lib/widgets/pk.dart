import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';
import 'common.dart';
import 'fx.dart';

const _red = Color(0xFFEF4444);
const _blue = Color(0xFF3B82F6);

/// Live PK score bar: red vs blue with a sliding split and a countdown.
class PkBar extends StatefulWidget {
  const PkBar({super.key, required this.pk});
  final Map<String, dynamic> pk;
  @override
  State<PkBar> createState() => _PkBarState();
}

class _PkBarState extends State<PkBar> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final red = asInt(widget.pk['red']);
    final blue = asInt(widget.pk['blue']);
    final total = red + blue;
    final split = total == 0 ? 0.5 : (red / total).clamp(0.08, 0.92).toDouble();
    final left = Duration(milliseconds: math.max(0, asInt(widget.pk['endsMs']) - DateTime.now().millisecondsSinceEpoch));
    final mm = left.inMinutes.toString().padLeft(2, '0');
    final ss = (left.inSeconds % 60).toString().padLeft(2, '0');
    final lastTen = left.inSeconds <= 10;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(children: [
        Row(children: [
          const Text('LAAL', style: TextStyle(color: _red, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1)),
          const Spacer(),
          AnimatedScale(
            scale: lastTen && left.inSeconds.isEven ? 1.15 : 1,
            duration: const Duration(milliseconds: 200),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [_red, Color(0xFF7C3AED), _blue]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('PK ', style: TextStyle(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, color: Colors.white)),
                Text('$mm:$ss', style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
            ),
          ),
          const Spacer(),
          const Text('NEELA', style: TextStyle(color: _blue, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1)),
        ]),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (_, box) => TweenAnimationBuilder<double>(
            tween: Tween<double>(end: split),
            duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => SizedBox(
              height: 24,
              child: Stack(clipBehavior: Clip.none, children: [
                Row(children: [
                  Container(
                    width: box.maxWidth * v,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [Color(0xFF991B1B), _red]),
                      borderRadius: BorderRadius.horizontal(left: Radius.circular(12)),
                    ),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 10),
                    child: Text(fmt(red), style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white, fontSize: 13)),
                  ),
                  Expanded(
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [_blue, Color(0xFF1E3A8A)]),
                        borderRadius: BorderRadius.horizontal(right: Radius.circular(12)),
                      ),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 10),
                      child: Text(fmt(blue), style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white, fontSize: 13)),
                    ),
                  ),
                ]),
                // spark where the two sides meet
                Positioned(
                  left: box.maxWidth * v - 14,
                  top: -4,
                  child: const Icon(Icons.flash_on, size: 30, color: Color(0xFFFFE58A), shadows: [Shadow(color: Colors.white, blurRadius: 10)]),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Result banner after a PK: winner side, final score and top supporters.
class PkResultOverlay extends StatelessWidget {
  const PkResultOverlay({super.key, required this.result});
  final Map<String, dynamic> result;
  @override
  Widget build(BuildContext context) {
    final w = result['winner'];
    final color = w == 'red' ? _red : w == 'blue' ? _blue : AppColors.zari;
    final title = w == 'draw' ? 'Barabar!' : '${w == 'red' ? 'Laal' : 'Neela'} team jeet gayi!';
    final top = ((w == 'blue' ? result['topBlue'] : result['topRed']) as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 30),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color, const Color(0xFF1A1040)]),
              border: Border.all(color: const Color(0xFFFFE58A), width: 2),
              boxShadow: [BoxShadow(color: color.withAlpha(140), blurRadius: 40)],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.emoji_events, size: 56, color: Color(0xFFFFE58A)),
              Text(title, textAlign: TextAlign.center, style: display(26, color: Colors.white)),
              const SizedBox(height: 4),
              Text('${fmt(asInt(result['red']))}  :  ${fmt(asInt(result['blue']))}', style: display(20, color: const Color(0xFFFFE58A))),
              if (top.isNotEmpty && w != 'draw') ...[
                const SizedBox(height: 12),
                const Text('Sab se bare supporters', style: TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 8),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final t in top)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(children: [
                        Avatar(user: AppUser.fromJson(Map<String, dynamic>.from(t['user'] as Map)), size: 40),
                        const SizedBox(height: 2),
                        Text(fmt(asInt(t['gold'])), style: const TextStyle(fontSize: 11, color: Color(0xFFFFE58A), fontWeight: FontWeight.w800)),
                      ]),
                    ),
                ]),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
