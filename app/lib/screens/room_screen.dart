import '../widgets/lucky_bag.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/room_controller.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import '../widgets/gift_fx.dart';
import 'gift_sheet.dart';
import 'sticker_sheet.dart';
import '../widgets/pk.dart';
import '../widgets/art.dart';
import '../widgets/decor.dart';
import 'room_settings_screen.dart';

class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key});
  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  final _chat = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _chat.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    });
  }

  Future<void> _send(RoomController c) async {
    final t = _chat.text.trim();
    if (t.isEmpty) return;
    final err = await c.sendChat(t);
    if (err != null) {
      if (mounted) toast(context, err);
    } else {
      _chat.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<RoomController>();
    final me = context.watch<Session>().me;
    _scrollDown();

    if (c.rid == null && !c.loading) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(c.error ?? 'Room closed', textAlign: TextAlign.center)),
      );
    }
    if (c.loading || c.roomId == null) {
      return const Scaffold(backgroundColor: AppColors.roomBg, body: Center(child: CircularProgressIndicator()));
    }
    final room = c.room;
    return Scaffold(
      backgroundColor: AppColors.roomBg,
      body: Container(
        decoration: BoxDecoration(
          color: AppColors.roomBg,
          image: DecorationImage(image: AssetImage(roomBackground(room['theme'] as String?)), fit: BoxFit.cover),
        ),
        child: SafeArea(
        child: Stack(children: [
          Column(children: [
            // header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 6),
              child: Row(children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _showInfo(context, c),
                    borderRadius: BorderRadius.circular(30),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
                      decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(30)),
                      child: Row(children: [
                        Avatar(user: AppUser.fromJson(Map<String, dynamic>.from(room['owner'] as Map)), size: 46, square: true, ring: const Color(0xFFFFE7A3)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text((room['title'] ?? '') as String, overflow: TextOverflow.ellipsis, style: display(17, color: AppColors.zari)),
                            Row(children: [
                              Pill('Lv ${room['level']}', color: const Color(0xFFE0483E)),
                              const SizedBox(width: 6),
                              Text('ID ${room['rid']}', style: const TextStyle(fontSize: 12, color: Color(0xFFD9D2F0))),
                            ]),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: c.meFlags['following'] == true ? 'Unfollow' : 'Follow',
                  icon: Icon(c.meFlags['following'] == true ? Icons.favorite : Icons.favorite_border, color: AppColors.coral),
                  onPressed: () async {
                    final api = context.read<Session>().api;
                    if (c.meFlags['following'] == true) {
                      await api.delete('/rooms/${c.rid}/follow');
                    } else {
                      await api.post('/rooms/${c.rid}/follow');
                    }
                    await c.refreshInfo();
                  },
                ),
                IconButton(tooltip: 'Minimize', icon: const Icon(Icons.expand_more), onPressed: () => Navigator.pop(context)),
                IconButton(
                  tooltip: 'Leave room',
                  icon: const Icon(Icons.power_settings_new),
                  onPressed: () async {
                    await c.close();
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(children: [
                Pill('♛ ${fmt(asInt(room['totalGifts']))}', color: const Color(0xFF6D3FD8), fg: AppColors.gold, fontSize: 14),
                const Spacer(),
                Pill('${c.online} online', color: Colors.white12, fontSize: 13),
              ]),
            ),
            if (c.pkRunning) PkBar(pk: c.pk!),
            // seats
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
              child: GridView.count(
                crossAxisCount: 5,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 6,
                childAspectRatio: 0.66,
                children: [
                  for (final s in c.seats)
                    _teamRing(
                      c.pkRunning ? RoomController.teamOfSeat(s.no) : null,
                      _SeatView(seat: s, speaking: s.user != null && c.speaking.contains(s.user!.id), sticker: s.user == null ? null : c.stickers[s.user!.id], onTap: () => _seatMenu(context, c, s, me)),
                    ),
                ],
              ),
            ),
            // chat lines
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: c.lines.length,
                itemBuilder: (_, i) => _LineView(line: c.lines[i]),
              ),
            ),
            // bottom bar
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _chat,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(c),
                    decoration: InputDecoration(
                      hintText: 'Chat...',
                      fillColor: Colors.white12,
                      isDense: true,
                      suffixIcon: IconButton(icon: const Icon(Icons.send, size: 20), onPressed: () => _send(c)),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (c.mySeat != null)
                  _RoundBtn(
                    icon: c.micOn ? Icons.mic : Icons.mic_off,
                    color: c.micOn ? const Color(0xFF16A34A) : Colors.white12,
                    tooltip: 'Mic',
                    onTap: c.toggleMic,
                  ),
                _RoundBtn(
                  icon: Icons.emoji_emotions,
                  color: const Color(0xFFF59E0B),
                  tooltip: 'Stickers',
                  onTap: () => showStickerSheet(context, c),
                ),
                _RoundBtn(
                  icon: Icons.card_giftcard,
                  color: const Color(0xFFC026D3),
                  tooltip: 'Gift',
                  onTap: () => showGiftSheet(context, c),
                ),
                _RoundBtn(
                  icon: Icons.redeem,
                  color: const Color(0xFFDC2626),
                  tooltip: 'Lucky bag',
                  onTap: () => showLuckyBagSheet(context, c),
                ),
                if (room['diceOn'] == true || c.isAdmin)
                  _RoundBtn(
                    icon: Icons.grid_view_rounded,
                    color: c.pkRunning ? const Color(0xFFDC2626) : Colors.white12,
                    tooltip: 'More',
                    onTap: () => _moreMenu(context, c, room),
                  ),
              ]),
            ),
          ]),
          Positioned(right: 10, bottom: 160, child: LuckyBagStack(controller: c)),
          Positioned.fill(child: RoomFxLayer(controller: c)),
          if (c.pkResult != null) Positioned.fill(child: PkResultOverlay(result: c.pkResult!)),
          if (c.victory != null || c.giftBanner != null)
            Positioned(
              top: 110,
              left: 24,
              right: 24,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.victory != null ? const Color(0xFF3E8E2E) : const Color(0xFF6D28D9),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: AppColors.gold, width: 2),
                  ),
                  child: Text(c.victory != null ? 'Victory! ${c.victory}' : c.giftBanner!, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ),
        ]),
      ),
      ),
    );
  }

  /// Red or blue glow around a seat while a PK is running.
  Widget _teamRing(String? team, Widget seat) {
    if (team == null) return seat;
    final color = team == 'red' ? const Color(0xFFEF4444) : const Color(0xFF3B82F6);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withAlpha(70), Colors.transparent]),
        border: Border.all(color: color.withAlpha(150)),
      ),
      child: seat,
    );
  }

  /// Dice, PK battle and room settings, in one sheet so the bar stays short.
  Future<void> _moreMenu(BuildContext context, RoomController c, Map<String, dynamic> room) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (room['diceOn'] == true) ListTile(leading: const Icon(Icons.casino, color: Color(0xFF60A5FA)), title: const Text('Roll the dice'), onTap: () => Navigator.pop(sheet, 'dice')),
          if (c.isAdmin) ListTile(leading: const Icon(Icons.sports_kabaddi, color: Color(0xFFF87171)), title: Text(c.pkRunning ? 'PK battle (running)' : 'PK battle'), onTap: () => Navigator.pop(sheet, 'pk')),
          if (c.isAdmin) ListTile(leading: const Icon(Icons.tune, color: AppColors.zari), title: const Text('Room settings'), onTap: () => Navigator.pop(sheet, 'settings')),
        ]),
      ),
    );
    if (!context.mounted || pick == null) return;
    if (pick == 'dice') {
      final e = await c.rollDice();
      if (e != null && context.mounted) toast(context, e);
    } else if (pick == 'pk') {
      _pkMenu(context, c);
    } else if (pick == 'settings') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoomSettingsScreen()));
    }
  }

  void _pkMenu(BuildContext context, RoomController c) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('PK battle', style: display(22)),
            const SizedBox(height: 6),
            const Text('Seats 1 to 7 are the Red team, seats 8 to 14 the Blue team. The team whose players get more gifts wins.', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 16),
            if (c.pkRunning)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                onPressed: () async {
                  Navigator.pop(sheet);
                  final e = await c.stopPk();
                  if (e != null && context.mounted) toast(context, e);
                },
                icon: const Icon(Icons.stop_circle),
                label: const Text('End PK now'),
              )
            else
              Row(children: [
                for (final m in const [3, 5, 10])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilledButton(
                        onPressed: () async {
                          Navigator.pop(sheet);
                          final e = await c.startPk(m);
                          if (e != null && context.mounted) toast(context, e);
                        },
                        child: Text('$m min'),
                      ),
                    ),
                  ),
              ]),
          ]),
        ),
      ),
    );
  }

  void _seatMenu(BuildContext context, RoomController c, Seat s, AppUser? me) {
    final mine = s.user != null && s.user!.id == me?.id;
    final actions = <(String, IconData, Future<void> Function())>[];
    Future<void> act(String a) async {
      final err = await c.seatAction(s.no, a);
      if (err != null && context.mounted) toast(context, err);
    }

    if (s.user == null) {
      if (!s.locked || c.isAdmin) actions.add(('Take seat ${s.no}', Icons.mic, () => act('take')));
      if (c.isAdmin) actions.add(s.locked ? ('Unlock seat', Icons.lock_open, () => act('unlock')) : ('Lock seat', Icons.lock, () => act('lock')));
    } else if (mine) {
      actions.add(('Leave seat', Icons.logout, () => act('leave')));
    } else {
      actions.add(('Send gift', Icons.card_giftcard, () async => showGiftSheet(context, c, preselect: s.user)));
      if (c.isAdmin) {
        actions.add(s.muted ? ('Unmute', Icons.mic, () => act('unmute')) : ('Mute', Icons.mic_off, () => act('mute')));
        actions.add(('Remove from seat', Icons.person_remove, () => act('kick')));
        actions.add(('Block from room', Icons.block, () async {
          try {
            await context.read<Session>().api.post('/rooms/${c.rid}/blocks', {'sid': s.user!.sid});
          } catch (e) {
            if (context.mounted) toast(context, e.toString());
          }
        }));
      }
    }
    if (actions.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface2,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (s.user != null)
            ListTile(leading: Avatar(user: s.user), title: Text(s.user!.name, style: TextStyle(color: nameColor(s.user!))), subtitle: UserBadges(user: s.user!)),
          for (final a in actions)
            ListTile(
              leading: Icon(a.$2),
              title: Text(a.$1),
              onTap: () {
                Navigator.pop(sheet);
                a.$3();
              },
            ),
        ]),
      ),
    );
  }

  void _showInfo(BuildContext context, RoomController c) {
    final r = c.room;
    final owner = AppUser.fromJson(Map<String, dynamic>.from(r['owner'] as Map));
    final exp = asInt(r['exp']);
    final next = asInt(r['nextExp']);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1442),
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.all(18), children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Avatar(user: owner, size: 80, square: true, ring: const Color(0xFFFFE7A3)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((r['title'] ?? '') as String, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFFFFB86B))),
                const SizedBox(height: 4),
                Text('${r['country']} · Room ID: ${r['rid']}', style: const TextStyle(color: Color(0xFFC9BFF0))),
                const SizedBox(height: 6),
                Row(children: [
                  Pill('Lv ${r['level']}', color: const Color(0xFFE0483E)),
                  const SizedBox(width: 8),
                  Expanded(child: LinearProgressIndicator(value: next == 0 ? 0 : (exp / next).clamp(0, 1).toDouble(), color: const Color(0xFFD946EF), backgroundColor: const Color(0xFF3D3366), minHeight: 8, borderRadius: BorderRadius.circular(4))),
                ]),
                const SizedBox(height: 4),
                Text('Exp ${fmt(exp)} / ${fmt(next)}', style: const TextStyle(fontSize: 12, color: Color(0xFFD8B4FE))),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            _stat('Visitors today', c.stats['visitorsToday'], const Color(0xFF8B3FE0)),
            const SizedBox(width: 8),
            _stat('Followers', c.stats['followers'], const Color(0xFFEA580C)),
            const SizedBox(width: 8),
            _stat('Admins', c.stats['admins'], const Color(0xFF2563EB)),
          ]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFF5B1F5E), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE8A33D), width: 2)),
            child: Row(children: [
              Avatar(user: owner, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${owner.name} · Owner', style: TextStyle(fontWeight: FontWeight.w800, color: nameColor(owner))),
                  const SizedBox(height: 6),
                  UserBadges(user: owner),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          const Text('Room Announcement', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.gold)),
          const SizedBox(height: 6),
          Text((r['announcement'] ?? '') as String, style: const TextStyle(height: 1.5, color: Color(0xFFE4DEFA))),
        ]),
      ),
    );
  }

  Widget _stat(String label, dynamic value, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(30)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 11)),
            Text('${value ?? 0}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ]),
        ),
      );
}

class _SeatView extends StatelessWidget {
  const _SeatView({required this.seat, required this.speaking, required this.onTap, this.sticker});
  final Seat seat;
  final bool speaking;
  final (String, int)? sticker;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final u = seat.user;
    final auraColor = u == null || u.svipLevel == 0 ? AppColors.firozi : svipFrameColors[(u.svipLevel - 1).clamp(0, 7)][1];
    return Pressable(
      onTap: onTap,
      child: Column(children: [
        SpeakingAura(
          active: speaking && !reduceMotion(context),
          size: 50,
          color: auraColor,
          child: u != null
              ? Stack(clipBehavior: Clip.none, children: [
                  FramedAvatar(user: u, size: 50),
                  if (seat.muted)
                    const Positioned(right: -2, bottom: -2, child: CircleAvatar(radius: 9, backgroundColor: AppColors.mehndi, child: Icon(Icons.mic_off, size: 11, color: Colors.white))),
                  if (sticker != null)
                    Positioned(left: -6, right: -6, top: -10, child: Center(child: StickerPop(key: ValueKey(sticker!.$2), emoji: sticker!.$1, size: 44))),
                ])
              : AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: seat.locked ? AppColors.surface : AppColors.raised,
                    border: Border.all(color: seat.locked ? const Color(0xFF3A2F70) : AppColors.zari.withAlpha(140), width: 1.5),
                  ),
                  child: Icon(seat.locked ? Icons.lock_rounded : Icons.mic_none_rounded, size: 20, color: seat.locked ? AppColors.muted : AppColors.zari),
                ),
        ),
        Text(u?.name ?? '${seat.no}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: u != null ? FontWeight.w700 : FontWeight.w500, color: u != null ? nameColor(u) : AppColors.muted)),
      ]),
    );
  }
}

class _LineView extends StatelessWidget {
  const _LineView({required this.line});
  final RoomLine line;
  @override
  Widget build(BuildContext context) {
    if (line.kind == 'system') {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(border: Border.all(color: Colors.white24), borderRadius: BorderRadius.circular(12)),
        child: Text(line.text, style: const TextStyle(color: Color(0xFFF0A6FF), height: 1.4)),
      );
    }
    if (line.kind == 'announcement') {
      return Container(
        margin: const EdgeInsets.only(bottom: 8, right: 60),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFF6D28D9), borderRadius: BorderRadius.circular(14)),
        child: Text(line.text, style: const TextStyle(height: 1.45)),
      );
    }
    final u = line.user;
    if (line.kind == 'sticker' && u != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Text('${u.name} ', style: TextStyle(fontWeight: FontWeight.w800, color: nameColor(u) == Colors.white ? const Color(0xFFFFB86B) : nameColor(u))),
          StickerPop(key: ValueKey(line), emoji: line.text, size: 34),
        ]),
      );
    }
    // SVIP3+ privilege: coloured chat bubble
    final bubble = line.kind == 'chat' && u != null && (u.svipLevel >= 3 || u.queen);
    final bubbleColors = u == null ? null : (u.queen ? queenFrameColors : svipFrameColors[(u.svipLevel - 1).clamp(0, 7)]);
    final bg = line.kind == 'gift' ? const Color(0xFF3A1F1A) : Colors.white10;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: bubble
            ? BoxDecoration(
                gradient: LinearGradient(colors: [bubbleColors![0].withAlpha(200), bubbleColors![0].withAlpha(90)]),
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(16), bottomLeft: Radius.circular(16), bottomRight: Radius.circular(16)),
                border: Border.all(color: bubbleColors![1], width: 1.2),
              )
            : BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Text.rich(TextSpan(children: [
          if (u != null) TextSpan(text: '${u.name} ', style: TextStyle(fontWeight: FontWeight.w800, color: nameColor(u) == Colors.white ? const Color(0xFFFFB86B) : nameColor(u))),
          TextSpan(text: line.text),
        ])),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, required this.color, required this.onTap, required this.tooltip});
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String tooltip;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(
          color: color,
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: tooltip,
            icon: Icon(icon, size: 21),
            onPressed: onTap,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 42, height: 42),
          ),
        ),
      );
}
