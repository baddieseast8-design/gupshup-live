import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/room_controller.dart';
import '../state/session.dart';
import '../theme.dart';
import 'art.dart';
import 'common.dart';
import 'gift_fx.dart';
import 'lucky_bag.dart';

/// Opens a room from anywhere (the broadcast bar lives above the navigator).
typedef RoomOpener = void Function(int rid);

/// Gold announcement bar that slides across the top of the app for everyone:
/// big gifts, big lucky wins, big lucky bags, and notices from the owner.
class BroadcastBar extends StatefulWidget {
  const BroadcastBar({super.key, required this.openRoom});
  final RoomOpener openRoom;
  @override
  State<BroadcastBar> createState() => _BroadcastBarState();
}

class _BroadcastBarState extends State<BroadcastBar> with SingleTickerProviderStateMixin {
  final List<Map<String, dynamic>> _queue = [];
  Map<String, dynamic>? _now;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 7000));
  void Function()? _off;

  @override
  void initState() {
    super.initState();
    _off = context.read<Session>().rt.on('broadcast', (d) {
      if (d is! Map || !mounted) return;
      _queue.add(Map<String, dynamic>.from(d));
      if (_queue.length > 20) _queue.removeAt(0);
      if (_now == null) _next();
    });
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() => _now = null);
        _next();
      }
    });
  }

  void _next() {
    if (_queue.isEmpty || !mounted) return;
    setState(() => _now = _queue.removeAt(0));
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _off?.call();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _now;
    if (m == null || !context.watch<Session>().loggedIn) return const SizedBox.shrink();
    final w = MediaQuery.of(context).size.width;
    final top = MediaQuery.of(context).padding.top + 6;
    final room = m['room'] is Map ? Map<String, dynamic>.from(m['room'] as Map) : null;
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      height: 46,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          // slide in from the right, rest in the middle, slide out to the left
          final t = _c.value;
          final dx = t < 0.12
              ? w * (1 - Curves.easeOutCubic.transform(t / 0.12))
              : t > 0.88
                  ? -w * Curves.easeInCubic.transform((t - 0.88) / 0.12)
                  : 0.0;
          return Transform.translate(offset: Offset(dx, 0), child: child);
        },
        child: Material(
          type: MaterialType.transparency,
          child: Center(
          child: GestureDetector(
            onTap: room == null ? null : () => widget.openRoom(asInt(room['rid'])),
            child: Container(
              constraints: BoxConstraints(maxWidth: w - 16),
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                gradient: LinearGradient(colors: _colors(m['kind'] as String?)),
                border: Border.all(color: const Color(0xFFFFE7A0), width: 1.2),
                boxShadow: [BoxShadow(color: Colors.black.withAlpha(90), blurRadius: 10, offset: const Offset(0, 3))],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: _content(m, room)),
            ),
          ),
          ),
        ),
      ),
    );
  }

  List<Color> _colors(String? kind) => switch (kind) {
        'bag' => const [Color(0xFFB3121F), Color(0xFFE0483E), Color(0xFFB3121F)],
        'lucky' => const [Color(0xFF166534), Color(0xFF22C55E), Color(0xFF166534)],
        'notice' => const [Color(0xFF4C1D95), Color(0xFF7C3AED), Color(0xFF4C1D95)],
        _ => const [Color(0xFF8A4A0A), Color(0xFFE0A030), Color(0xFF8A4A0A)],
      };

  List<Widget> _content(Map<String, dynamic> m, Map<String, dynamic>? room) {
    final kind = m['kind'] as String?;
    const txt = TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(color: Colors.black54, blurRadius: 3)]);
    final from = m['from'] is Map ? AppUser.fromJson(Map<String, dynamic>.from(m['from'] as Map)) : null;
    final where = room == null ? '' : ' in ${room['title']}';
    Widget lead;
    String text;
    Widget? tail;
    switch (kind) {
      case 'gift':
        final to = m['to'] is Map ? AppUser.fromJson(Map<String, dynamic>.from(m['to'] as Map)) : null;
        final gift = Map<String, dynamic>.from(m['gift'] as Map);
        final more = asInt(m['toCount']) > 1 ? ' and ${asInt(m['toCount']) - 1} more' : '';
        lead = Avatar(user: from, size: 36);
        text = '${from?.name ?? ''} sent ${gift['name']} x${m['qty']} to ${to?.name ?? ''}$more$where';
        tail = GiftIcon(id: gift['id'] as String, size: 36);
      case 'lucky':
        lead = Avatar(user: from, size: 36);
        text = '${from?.name ?? ''} won ${fmtCoins(asInt(m['coins']))} coins with ${(m['gift'] as Map?)?['name'] ?? 'a lucky gift'}$where';
        tail = const CoinIcon(size: 30);
      case 'bag':
        lead = Avatar(user: from, size: 36);
        text = '${from?.name ?? ''} dropped a ${fmtCoins(asInt(m['coins']))} coin lucky bag$where. Go grab it!';
        tail = const LuckyBagIcon(size: 34);
      default:
        lead = const CircleAvatar(radius: 18, backgroundColor: Color(0x33FFFFFF), child: Icon(Icons.campaign, color: AppColors.zari, size: 22));
        text = '${m['text'] ?? ''}';
    }
    return [
      lead,
      const SizedBox(width: 8),
      Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt)),
      if (tail != null) ...[const SizedBox(width: 6), tail],
    ];
  }
}

/// Keeps the room opener reachable from the bar (which sits above the Navigator).
class BroadcastHost extends StatelessWidget {
  const BroadcastHost({super.key, required this.child, required this.navigator});
  final Widget child;
  final GlobalKey<NavigatorState> navigator;
  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      child,
      BroadcastBar(openRoom: (rid) {
        final ctx = navigator.currentContext;
        if (ctx == null) return;
        final c = context.read<RoomController>();
        if (c.rid == rid) return;
        _openFromBar(ctx, rid);
      }),
    ]);
  }
}

/// Set by the shell so the bar can open rooms the same way the home list does.
Future<void> Function(BuildContext context, int rid)? openRoomFromBar;

void _openFromBar(BuildContext ctx, int rid) {
  final f = openRoomFromBar;
  if (f != null) unawaited(f(ctx, rid));
}
