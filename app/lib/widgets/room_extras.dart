import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/room_controller.dart';
import '../state/session.dart';
import '../theme.dart';
import 'art.dart';
import 'common.dart';
import 'fx.dart';
import 'gift_fx.dart';
import 'tags.dart';

/// Room level badge: a house with the level, colour by tier, light sweeping over it.
class RoomLevelBadge extends StatefulWidget {
  const RoomLevelBadge({super.key, required this.level, this.height = 20});
  final int level;
  final double height;
  @override
  State<RoomLevelBadge> createState() => _RoomLevelBadgeState();
}

const _roomTiers = <List<Color>>[
  [Color(0xFF5B6B8C), Color(0xFF9DB0D6)], // 0-9
  [Color(0xFF1F8A70), Color(0xFF7FE3C4)], // 10-19
  [Color(0xFF2563EB), Color(0xFF93C5FD)], // 20-29
  [Color(0xFF7C3AED), Color(0xFFD8B4FE)], // 30-39
  [Color(0xFFDB2777), Color(0xFFFBCFE8)], // 40-49
  [Color(0xFFB45309), Color(0xFFFFE08A)], // 50+
];

class _RoomLevelBadgeState extends State<RoomLevelBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tier = _roomTiers[(widget.level ~/ 10).clamp(0, 5)];
    final h = widget.height;
    final still = reduceMotion(context);
    final body = Container(
      height: h,
      padding: EdgeInsets.only(left: 2, right: h * 0.45),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [tier[0], tier[0].withValues(alpha: 0.75)]),
        borderRadius: BorderRadius.circular(h / 2),
        border: Border.all(color: tier[1], width: 1.2),
        boxShadow: [BoxShadow(color: tier[0].withValues(alpha: 0.6), blurRadius: 6)],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: h - 4,
          height: h - 4,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [tier[1], tier[0]])),
          child: Icon(Icons.home_rounded, size: h * 0.62, color: Colors.white),
        ),
        SizedBox(width: h * 0.2),
        OutlinedText('Lv ${widget.level}', size: h * 0.58, color: Colors.white),
      ]),
    );
    if (still) return body;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) {
          final x = -1.5 + 3.5 * _c.value;
          return LinearGradient(
            begin: Alignment(x - 0.4, -1),
            end: Alignment(x + 0.4, 1),
            colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.45), Colors.white.withValues(alpha: 0)],
          ).createShader(r);
        },
        child: child,
      ),
      child: body,
    );
  }
}

/// The room notice, scrolling slowly under the header. Tap for the full text.
class NoticeBar extends StatefulWidget {
  const NoticeBar({super.key, required this.text});
  final String text;
  @override
  State<NoticeBar> createState() => _NoticeBarState();
}

class _NoticeBarState extends State<NoticeBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.text.replaceAll('\n', '   ');
    const style = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFFFFF1C9));
    return GestureDetector(
      onTap: () => showDialog(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Room notice'),
          content: SingleChildScrollView(child: Text(widget.text, style: const TextStyle(height: 1.5))),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Close'))],
        ),
      ),
      child: Container(
        height: 28,
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        padding: const EdgeInsets.only(left: 4, right: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xCC7A3B00), Color(0x887A3B00), Color(0x22000000)]),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x88FFC861)),
        ),
        child: Row(children: [
          Container(
            width: 22,
            height: 22,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFFB020)),
            child: const Icon(Icons.campaign_rounded, size: 15, color: Color(0xFF4A2300)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRect(
              child: LayoutBuilder(builder: (_, box) {
                final tp = TextPainter(text: TextSpan(text: line, style: style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
                if (tp.width <= box.maxWidth || reduceMotion(context)) {
                  return Align(alignment: Alignment.centerLeft, child: Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: style));
                }
                final gap = 60.0;
                final run = tp.width + gap;
                return AnimatedBuilder(
                  animation: _c,
                  builder: (_, __) => OverflowBox(
                    maxWidth: double.infinity,
                    alignment: Alignment.centerLeft,
                    child: Transform.translate(
                      offset: Offset(-run * _c.value, 0),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(line, style: style),
                        SizedBox(width: gap),
                        Text(line, style: style),
                      ]),
                    ),
                  ),
                );
              }),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Coins a seated person got while the seat calculator is on.
class CalcPill extends StatelessWidget {
  const CalcPill({super.key, required this.coins});
  final int coins;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: const Color(0xCC3B1A00),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFFC861), width: 0.8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const CoinIcon(size: 10),
          const SizedBox(width: 2),
          Text(shortNum(coins), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.gold)),
        ]),
      );
}

String shortNum(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(n >= 10000000 ? 0 : 1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}K';
  return '$n';
}

/// Quick seat reactions: id sent to the server -> emoji shown.
const seatReactions = <(String, String)>[
  ('laugh', '😂'),
  ('love', '😍'),
  ('clap', '👏'),
  ('fire', '🔥'),
  ('wow', '😮'),
  ('cry', '😭'),
  ('cool', '😎'),
  ('party', '🎉'),
  ('kiss', '😘'),
  ('angry', '😡'),
  ('heart', '❤️'),
  ('rose', '🌹'),
];
String reactionEmoji(String id) => seatReactions.firstWhere((r) => r.$1 == id, orElse: () => ('', '✨')).$2;

/// An emoji popping out of a seat, bouncing and floating up.
class ReactionPop extends StatefulWidget {
  const ReactionPop({super.key, required this.emoji, this.size = 38});
  final String emoji;
  final double size;
  @override
  State<ReactionPop> createState() => _ReactionPopState();
}

class _ReactionPopState extends State<ReactionPop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value;
          final scale = t < 0.18 ? Curves.elasticOut.transform(t / 0.18) * 1.15 : 1.15 - 0.15 * ((t - 0.18) / 0.82);
          final wobble = math.sin(t * math.pi * 6) * 0.12 * (1 - t);
          final dy = -18 * Curves.easeOut.transform(t);
          final fade = t > 0.8 ? (1 - t) / 0.2 : 1.0;
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.rotate(angle: wobble, child: Transform.scale(scale: scale, child: Text(widget.emoji, style: TextStyle(fontSize: widget.size)))),
            ),
          );
        },
      );
}

Future<void> showReactionPicker(BuildContext context, RoomController c) async {
  final pick = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.surface,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('React on your seat', style: display(18)),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 6,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final r in seatReactions)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.pop(sheet, r.$1),
                  child: Center(child: Text(r.$2, style: const TextStyle(fontSize: 32))),
                ),
            ],
          ),
        ]),
      ),
    ),
  );
  if (pick == null) return;
  final e = await c.react(pick);
  if (e != null && context.mounted) toast(context, e);
}

/// Admin view of who is waiting for the mic, with invite by ID.
Future<void> showMicQueueSheet(BuildContext context, RoomController c) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (sheet) => ChangeNotifierProvider.value(
      value: c,
      child: Consumer<RoomController>(
        builder: (ctx, c, _) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 12 + MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Text('Mic requests', style: display(20)),
                const Spacer(),
                TextButton.icon(onPressed: () => _inviteById(ctx, c), icon: const Icon(Icons.person_add_alt_1, size: 18), label: const Text('Invite by ID')),
              ]),
              const SizedBox(height: 4),
              Text(c.micApproval ? 'People must ask before they can sit. Let them in from here.' : 'Anyone can take a free seat. Turn on "Mic needs approval" in room settings to use requests.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              const SizedBox(height: 10),
              if (c.micQueue.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 26), child: Center(child: Text('Nobody is waiting right now', style: TextStyle(color: AppColors.muted))))
              else
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.5),
                  child: ListView(shrinkWrap: true, children: [
                    for (final u in c.micQueue)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: FramedAvatar(user: u, size: 42),
                        title: Text(u.name, style: TextStyle(color: nameColor(u), fontWeight: FontWeight.w800)),
                        subtitle: TagsAndId(user: u),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: 'Decline',
                            icon: const Icon(Icons.close_rounded, color: Color(0xFFF87171)),
                            onPressed: () async {
                              final e = await c.declineMic(u);
                              if (e != null && ctx.mounted) toast(ctx, e);
                            },
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A), visualDensity: VisualDensity.compact),
                            onPressed: () async {
                              final e = await c.approveMic(u);
                              if (e != null && ctx.mounted) toast(ctx, e);
                            },
                            child: const Text('Let in'),
                          ),
                        ]),
                      ),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    ),
  );
}

Future<void> _inviteById(BuildContext context, RoomController c, {int? seat}) async {
  final t = TextEditingController();
  final sid = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(seat == null ? 'Invite to the mic' : 'Invite to seat $seat'),
      content: TextField(controller: t, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'User ID (they must be in the room)')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, t.text.trim()), child: const Text('Invite')),
      ],
    ),
  );
  final n = int.tryParse(sid ?? '');
  if (n == null) return;
  final e = await c.inviteToMic(n, seat: seat);
  if (context.mounted) toast(context, e ?? 'Invite sent');
}

Future<void> inviteToSeat(BuildContext context, RoomController c, int seat) => _inviteById(context, c, seat: seat);

/// Top supporters (today / week / all time) and the room gift wall.
Future<void> showRoomBoard(BuildContext context, RoomController c, {int tab = 0}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1A1236),
    builder: (_) => FractionallySizedBox(heightFactor: 0.78, child: _RoomBoard(rid: c.rid!, initialTab: tab)),
  );
}

class _RoomBoard extends StatefulWidget {
  const _RoomBoard({required this.rid, required this.initialTab});
  final int rid;
  final int initialTab;
  @override
  State<_RoomBoard> createState() => _RoomBoardState();
}

class _RoomBoardState extends State<_RoomBoard> {
  late int _tab = widget.initialTab;
  String _period = 'day';
  List<Map<String, dynamic>>? _rank;
  List<Map<String, dynamic>>? _wall;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    try {
      if (_tab == 0) {
        setState(() => _rank = null);
        final r = await api.get('/rooms/${widget.rid}/ranking', {'period': _period});
        if (mounted) setState(() => _rank = (r['ranking'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList());
      } else {
        final r = await api.get('/rooms/${widget.rid}/giftwall');
        if (mounted) setState(() => _wall = (r['gifts'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList());
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const SizedBox(height: 10),
      Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Row(children: [
          for (final t in const [(0, 'Top supporters'), (1, 'Gift wall')])
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: GestureDetector(
                onTap: () {
                  setState(() => _tab = t.$1);
                  _load();
                },
                child: Text(t.$2, style: display(_tab == t.$1 ? 20 : 16, color: _tab == t.$1 ? AppColors.gold : AppColors.muted)),
              ),
            ),
        ]),
      ),
      if (_tab == 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final p in const [('day', 'Today'), ('week', 'This week'), ('all', 'All time')])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(p.$2),
                  selected: _period == p.$1,
                  onSelected: (_) {
                    setState(() => _period = p.$1);
                    _load();
                  },
                ),
              ),
          ]),
        ),
      Expanded(child: _tab == 0 ? _ranking() : _giftWall()),
    ]);
  }

  Widget _ranking() {
    final list = _rank;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) return const Center(child: Text('No gifts yet. Be the first supporter!', style: TextStyle(color: AppColors.muted)));
    const medal = [Color(0xFFFFC94A), Color(0xFFD9E2EC), Color(0xFFE8A87C)];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      itemCount: list.length,
      itemBuilder: (_, i) {
        final u = AppUser.fromJson(Map<String, dynamic>.from(list[i]['user'] as Map));
        final coins = asInt(list[i]['coins']);
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: i < 3 ? medal[i].withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: i < 3 ? medal[i].withValues(alpha: 0.5) : Colors.white10),
          ),
          child: Row(children: [
            SizedBox(
              width: 28,
              child: i < 3 ? Icon(Icons.emoji_events_rounded, color: medal[i], size: 22) : Text('${i + 1}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted)),
            ),
            const SizedBox(width: 6),
            FramedAvatar(user: u, size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: nameColor(u))),
                UserTags(user: u, compact: true),
              ]),
            ),
            Text(fmtCoins(coins), style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.gold)),
          ]),
        );
      },
    );
  }

  Widget _giftWall() {
    final list = _wall;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) return const Center(child: Text('The wall fills up as gifts arrive in this room', style: TextStyle(color: AppColors.muted)));
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.78),
      itemCount: list.length,
      itemBuilder: (_, i) {
        final g = list[i];
        return Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3B2A78), Color(0xFF241A4C)]),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: i == 0 ? AppColors.gold : Colors.white12),
          ),
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            Expanded(child: FittedBox(child: GiftIcon(id: '${g['giftId']}', size: 56))),
            Text('x${fmtCoins(asInt(g['qty']))}', style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(shortNum(asInt(g['coins'])), style: const TextStyle(fontSize: 11, color: AppColors.gold)),
          ]),
        );
      },
    );
  }
}

/// Truth or Dare: names spin like a roulette, land on someone, then the card shows.
class TodOverlay extends StatefulWidget {
  const TodOverlay({super.key, required this.data, required this.seats, required this.onClose});
  final Map<String, dynamic> data;
  final List<Seat> seats;
  final VoidCallback onClose;
  @override
  State<TodOverlay> createState() => _TodOverlayState();
}

class _TodOverlayState extends State<TodOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final chosen = AppUser.fromJson(Map<String, dynamic>.from(d['user'] as Map));
    final seated = widget.seats.where((s) => s.user != null).map((s) => s.user!).toList();
    if (seated.isEmpty) seated.add(chosen);
    final truth = d['kind'] == 'truth';
    final accent = truth ? const Color(0xFF38BDF8) : const Color(0xFFF43F5E);
    return GestureDetector(
      onTap: widget.onClose,
      child: Container(
        color: Colors.black54,
        alignment: Alignment.center,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final spinning = _c.value < 1;
            // slows down like a wheel: many steps at first, few at the end
            final step = (Curves.easeOutCubic.transform(_c.value) * 26).floor();
            final shown = spinning ? seated[step % seated.length] : chosen;
            return Container(
              width: 300,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [const Color(0xFF2A1B5E), accent.withValues(alpha: 0.65)]),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: accent, width: 2),
                boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 30)],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(spinning ? 'Truth or Dare' : (truth ? 'TRUTH' : 'DARE'), style: display(spinning ? 20 : 30, color: spinning ? AppColors.zari : Colors.white)),
                const SizedBox(height: 14),
                AnimatedScale(
                  scale: spinning ? 1 : 1.12,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.elasticOut,
                  child: FramedAvatar(user: shown, size: 74),
                ),
                const SizedBox(height: 8),
                Text(shown.name, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: nameColor(shown))),
                AnimatedOpacity(
                  opacity: spinning ? 0 : 1,
                  duration: const Duration(milliseconds: 350),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(16)),
                      child: Text('${d['prompt']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                if (!spinning) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Tap to close', style: TextStyle(fontSize: 11, color: Colors.white60))),
              ]),
            );
          },
        ),
      ),
    );
  }
}

Future<void> showTodMenu(BuildContext context, RoomController c) async {
  final kind = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.surface,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Truth or Dare', style: display(22)),
          const SizedBox(height: 4),
          const Text('The wheel picks someone on the mic and gives them a question or a challenge.', style: TextStyle(color: AppColors.muted)),
          const SizedBox(height: 16),
          Row(children: [
            for (final k in const [('truth', 'Truth', Color(0xFF0284C7)), ('random', 'Surprise me', Color(0xFF7C3AED)), ('dare', 'Dare', Color(0xFFE11D48))])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilledButton(style: FilledButton.styleFrom(backgroundColor: k.$3, padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: () => Navigator.pop(sheet, k.$1), child: Text(k.$2)),
                ),
              ),
          ]),
        ]),
      ),
    ),
  );
  if (kind == null) return;
  final e = await c.truthOrDare(kind);
  if (e != null && context.mounted) toast(context, e);
}

/// Music player for whoever is on a seat.
Future<void> showMusicSheet(BuildContext context, RoomController c) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    builder: (sheet) => ChangeNotifierProvider.value(
      value: c,
      child: Consumer<RoomController>(
        builder: (ctx, c, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const _Vinyl(spinning: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Room music', style: display(20)),
                    Text(c.myTrack ?? (c.nowPlaying != null ? 'Now playing: ${c.nowPlaying}' : 'Play a song from your phone for everyone'),
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              if (c.mySeat == null)
                const Text('Take a seat first. The song plays through your mic.', style: TextStyle(color: AppColors.zari))
              else ...[
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        final e = await c.pickAndPlayMusic();
                        if (e != null && ctx.mounted) toast(ctx, e);
                      },
                      icon: const Icon(Icons.library_music_rounded),
                      label: Text(c.myTrack == null ? 'Choose a song' : 'Change song'),
                    ),
                  ),
                  if (c.myTrack != null) ...[
                    const SizedBox(width: 8),
                    IconButton.filledTonal(onPressed: c.toggleMusicPause, icon: Icon(c.myTrackPaused ? Icons.play_arrow_rounded : Icons.pause_rounded)),
                    IconButton.filledTonal(onPressed: c.stopMusic, icon: const Icon(Icons.stop_rounded)),
                  ],
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  const Icon(Icons.volume_down_rounded, color: AppColors.muted),
                  Expanded(
                    child: Slider(value: c.musicVolume.toDouble(), min: 0, max: 100, divisions: 20, label: '${c.musicVolume}', onChanged: (v) => c.setMusicVolume(v.round())),
                  ),
                  const Icon(Icons.volume_up_rounded, color: AppColors.muted),
                ]),
                const Text('Only play music you have the right to share.', style: TextStyle(fontSize: 11, color: AppColors.muted)),
              ],
            ]),
          ),
        ),
      ),
    ),
  );
}

class _Vinyl extends StatefulWidget {
  const _Vinyl({required this.spinning});
  final bool spinning;
  @override
  State<_Vinyl> createState() => _VinylState();
}

class _VinylState extends State<_Vinyl> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [Color(0xFF111111), Color(0xFF3A3A3A), Color(0xFF111111), Color(0xFF3A3A3A), Color(0xFF111111)]),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFFF4FA3), Color(0xFFFFB020)])),
          ),
        ),
      );
}

/// Small "now playing" chip under the header.
class NowPlayingChip extends StatelessWidget {
  const NowPlayingChip({super.key, required this.title, required this.onTap});
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
          decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x66FF4FA3))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 20, height: 20, child: FittedBox(child: _Vinyl(spinning: true))),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFFFC2E2))),
            ),
          ]),
        ),
      );
}

/// Ask the user about a mic invite as soon as it arrives.
class MicInviteListener extends StatefulWidget {
  const MicInviteListener({super.key, required this.controller, required this.child});
  final RoomController controller;
  final Widget child;
  @override
  State<MicInviteListener> createState() => _MicInviteListenerState();
}

class _MicInviteListenerState extends State<MicInviteListener> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  @override
  void initState() {
    super.initState();
    _sub = widget.controller.invites.stream.listen(_ask);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _ask(Map<String, dynamic> inv) async {
    if (!mounted) return;
    final from = inv['from'] is Map ? AppUser.fromJson(Map<String, dynamic>.from(inv['from'] as Map)) : null;
    final seat = inv['seat'];
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Join the mic?'),
        content: Row(children: [
          if (from != null) Avatar(user: from, size: 44),
          const SizedBox(width: 12),
          Expanded(child: Text('${from?.name ?? 'The host'} invited you to ${seat == null ? 'the mic' : 'seat $seat'}.')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Join')),
        ],
      ),
    );
    final e = await widget.controller.answerInvite(yes == true);
    if (e != null && mounted) toast(context, e);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
