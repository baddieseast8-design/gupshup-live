import 'dart:async';
import 'package:flutter/material.dart';
import '../models.dart';
import '../state/room_controller.dart';
import '../theme.dart';
import 'common.dart';
import 'fx.dart';

class GiftVisual {
  const GiftVisual(this.icon, this.color);
  final IconData icon;
  final Color color;
}

GiftVisual giftVisual(String id) {
  switch (id) {
    case 'rose':
      return const GiftVisual(Icons.local_florist, AppColors.mehndi);
    case 'chai':
      return const GiftVisual(Icons.coffee, Color(0xFFD9A066));
    case 'heart':
      return const GiftVisual(Icons.favorite, Color(0xFFFF5A7A));
    case 'mic':
      return const GiftVisual(Icons.mic, AppColors.firozi);
    case 'crown':
      return const GiftVisual(Icons.workspace_premium, AppColors.zari);
    case 'car':
      return const GiftVisual(Icons.directions_car_filled, Color(0xFF6FB6FF));
    case 'rocket':
      return const GiftVisual(Icons.rocket_launch, Color(0xFFFF9D5C));
    case 'castle':
      return const GiftVisual(Icons.castle, Color(0xFFE6C9FF));
    case 'lucky_clover':
      return const GiftVisual(Icons.auto_awesome, Color(0xFF8FE39B));
    default:
      return const GiftVisual(Icons.card_giftcard, AppColors.zari);
  }
}

/// Gift icon on a soft disc, used in the gift panel and the animations.
class GiftIcon extends StatelessWidget {
  const GiftIcon({super.key, required this.id, this.size = 44});
  final String id;
  final double size;
  @override
  Widget build(BuildContext context) {
    final v = giftVisual(id);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [v.color.withAlpha(110), v.color.withAlpha(25)]),
      ),
      child: Icon(v.icon, color: v.color, size: size * 0.58),
    );
  }
}

/// Everything that flies over the room: big gift celebrations,
/// combo strips for small gifts, and VIP entry floats.
class RoomFxLayer extends StatefulWidget {
  const RoomFxLayer({super.key, required this.controller});
  final RoomController controller;
  @override
  State<RoomFxLayer> createState() => _RoomFxLayerState();
}

class _Combo {
  _Combo(this.fx, this.count);
  final RoomFx fx;
  int count;
  int bump = 0;
  Timer? timer;
  String get key => '${fx.from.id}-${fx.to?.id}-${fx.giftId}';
}

class _RoomFxLayerState extends State<RoomFxLayer> with TickerProviderStateMixin {
  StreamSubscription<RoomFx>? _sub;
  final List<RoomFx> _bigQueue = [];
  RoomFx? _big;
  late final AnimationController _bigC = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  final List<_Combo> _combos = [];
  final List<RoomFx> _entryQueue = [];
  RoomFx? _entry;
  late final AnimationController _entryC = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void initState() {
    super.initState();
    _sub = widget.controller.fx.stream.listen(_onFx);
    _bigC.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() => _big = null);
        _nextBig();
      }
    });
    _entryC.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() => _entry = null);
        _nextEntry();
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    for (final c in _combos) {
      c.timer?.cancel();
    }
    _bigC.dispose();
    _entryC.dispose();
    super.dispose();
  }

  void _onFx(RoomFx f) {
    if (!mounted) return;
    if (f.kind == 'entry') {
      _entryQueue.add(f);
      if (_entry == null) _nextEntry();
      return;
    }
    if (f.big) {
      _bigQueue.add(f);
      if (_big == null) _nextBig();
    }
    _combo(f);
  }

  void _combo(RoomFx f) {
    final key = '${f.from.id}-${f.to?.id}-${f.giftId}';
    _Combo? found;
    for (final x in _combos) {
      if (x.key == key) found = x;
    }
    final _Combo c = found ?? _Combo(f, 0);
    setState(() {
      c.count += f.qty;
      c.bump++;
      if (found == null) {
        _combos.add(c);
        if (_combos.length > 2) {
          _combos.first.timer?.cancel();
          _combos.removeAt(0);
        }
      }
    });
    c.timer?.cancel();
    c.timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _combos.remove(c));
    });
  }

  void _nextBig() {
    if (_bigQueue.isEmpty) return;
    setState(() => _big = _bigQueue.removeAt(0));
    _bigC.forward(from: 0);
  }

  void _nextEntry() {
    if (_entryQueue.isEmpty) return;
    setState(() => _entry = _entryQueue.removeAt(0));
    _entryC.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return IgnorePointer(
      child: Stack(children: [
        // combo strips (left side, above chat)
        Positioned(
          left: 0,
          bottom: 150,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final c in _combos) _ComboStrip(key: ValueKey(c.key), combo: c),
          ]),
        ),
        // VIP entry float
        if (_entry != null)
          Positioned(
            top: 120,
            left: 12,
            right: 12,
            child: AnimatedBuilder(
              animation: _entryC,
              builder: (_, child) {
                final t = _entryC.value;
                // slide in from the right, hold, slide out to the left
                final x = t < 0.25
                    ? w * (1 - Curves.easeOutCubic.transform(t / 0.25))
                    : t > 0.8
                        ? -w * Curves.easeInCubic.transform((t - 0.8) / 0.2)
                        : 0.0;
                return Transform.translate(offset: Offset(x, 0), child: child);
              },
              child: _EntryFloat(user: _entry!.from),
            ),
          ),
        // big gift celebration
        if (_big != null)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _bigC,
              builder: (_, __) => _BigGift(fx: _big!, t: _bigC.value),
            ),
          ),
      ]),
    );
  }
}

class _ComboStrip extends StatelessWidget {
  const _ComboStrip({super.key, required this.combo});
  final _Combo combo;
  @override
  Widget build(BuildContext context) {
    final f = combo.fx;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: -1, end: 0),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      builder: (_, v, child) => Transform.translate(offset: Offset(v * 260, 0), child: child),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.horizontal(right: Radius.circular(30)),
          gradient: LinearGradient(colors: [AppColors.mehndi.withAlpha(230), AppColors.raised.withAlpha(0)]),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Avatar(user: f.from, size: 34),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(f.from.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            Text('ne ${f.to?.name ?? ''} ko ${f.giftName}', style: const TextStyle(fontSize: 11, color: AppColors.ivory)),
          ]),
          const SizedBox(width: 6),
          GiftIcon(id: f.giftId, size: 38),
          const SizedBox(width: 6),
          // the count pops every time it grows
          TweenAnimationBuilder<double>(
            key: ValueKey(combo.bump),
            tween: Tween(begin: 1.7, end: 1),
            duration: const Duration(milliseconds: 320),
            curve: Curves.elasticOut,
            builder: (_, s, child) => Transform.scale(scale: s, child: child),
            child: Text('x${combo.count}', style: display(26, color: AppColors.zari)),
          ),
        ]),
      ),
    );
  }
}

class _EntryFloat extends StatelessWidget {
  const _EntryFloat({required this.user});
  final AppUser user;
  @override
  Widget build(BuildContext context) {
    final colors = user.queen ? queenFrameColors : svipFrameColors[(user.svipLevel - 1).clamp(0, 7)];
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(colors: [colors[0], colors[0].withAlpha(60)]),
        border: Border.all(color: colors[1], width: 1.5),
      ),
      child: Row(children: [
        SvipFrame(level: user.svipLevel, queen: user.queen, size: 38, child: Avatar(user: user, size: 38)),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: user.name, style: display(16, color: colors[1])),
            const TextSpan(text: '  aa gaye'),
          ]), overflow: TextOverflow.ellipsis),
        ),
      ]),
    );
  }
}

class _BigGift extends StatelessWidget {
  const _BigGift({required this.fx, required this.t});
  final RoomFx fx;
  final double t;
  @override
  Widget build(BuildContext context) {
    final v = giftVisual(fx.giftId);
    final fadeIn = (t / 0.12).clamp(0.0, 1.0);
    final fadeOut = t > 0.82 ? (1 - (t - 0.82) / 0.18) : 1.0;
    final opacity = (fadeIn * fadeOut).clamp(0.0, 1.0);
    final pop = Curves.elasticOut.transform((t / 0.45).clamp(0.0, 1.0));
    final burst = ((t - 0.05) / 0.7).clamp(0.0, 1.0);
    return Opacity(
      opacity: opacity,
      child: Container(
        color: Colors.black.withAlpha(110),
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: CustomPaint(painter: BurstPainter(burst, v.color))),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Transform.scale(scale: 0.3 + 0.7 * pop, child: GiftIcon(id: fx.giftId, size: 170)),
            const SizedBox(height: 18),
            Text('${fx.giftName} x${fx.qty}', style: display(34, color: AppColors.zari)),
            const SizedBox(height: 6),
            Text('${fx.from.name}  ne  ${fx.to?.name ?? ''}  ko bheja', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ]),
        ]),
      ),
    );
  }
}
