import '../widgets/tags.dart';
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
import '../widgets/room_motion.dart';
import '../widgets/room_extras.dart';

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
    final theme = room['theme'] as String?;
    final notice = ((room['announcement'] ?? '') as String).trim();
    return Scaffold(
      backgroundColor: AppColors.roomBg,
      body: MicInviteListener(
        controller: c,
        child: Stack(children: [
        Positioned.fill(child: Image.asset(roomBackground(theme), fit: BoxFit.cover)),
        Positioned.fill(child: RoomMotion(key: ValueKey(theme), effect: roomEffect(theme))),
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, 0.5, 1], colors: [Color(0x00000000), Color(0x22000000), Color(0x99000000)]),
              ),
            ),
          ),
        ),
        SafeArea(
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
                        _RoomCover(cover: room['cover'] as String?, owner: AppUser.fromJson(Map<String, dynamic>.from(room['owner'] as Map)), size: 46),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text((room['title'] ?? '') as String, overflow: TextOverflow.ellipsis, style: display(17, color: AppColors.zari)),
                            Row(children: [
                              RoomLevelBadge(level: asInt(room['level']), height: 18),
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
                IconButton(
                  tooltip: c.speakerOn ? 'Mute room sound' : 'Turn room sound on',
                  icon: Icon(c.speakerOn ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: c.speakerOn ? Colors.white : const Color(0xFFF87171)),
                  onPressed: () async {
                    await c.toggleSpeaker();
                    if (context.mounted) toast(context, c.speakerOn ? 'Room sound on' : 'Room sound off (only for you)');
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
                GestureDetector(
                  onTap: () => showRoomBoard(context, c),
                  child: Pill('♛ ${fmt(asInt(room['totalGifts']))}', color: const Color(0xFF6D3FD8), fg: AppColors.gold, fontSize: 14),
                ),
                const SizedBox(width: 6),
                _miniBtn(Icons.emoji_events_rounded, const Color(0xFFFFC94A), 'Top supporters', () => showRoomBoard(context, c)),
                _miniBtn(Icons.redeem_rounded, const Color(0xFFFF7AB6), 'Gift wall', () => showRoomBoard(context, c, tab: 1)),
                if (c.isAdmin && (c.micApproval || c.micQueue.isNotEmpty))
                  GestureDetector(
                    onTap: () => showMicQueueSheet(context, c),
                    child: Container(
                      margin: const EdgeInsets.only(left: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: c.micQueue.isEmpty ? Colors.white12 : const Color(0xFF16A34A),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.back_hand_rounded, size: 14),
                        const SizedBox(width: 4),
                        Text('${c.micQueue.length}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                const Spacer(),
                Pill('${c.online} online', color: Colors.white12, fontSize: 13),
              ]),
            ),
            if (notice.isNotEmpty) NoticeBar(text: notice),
            if (c.nowPlaying != null || c.calcOn)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: Row(children: [
                  if (c.nowPlaying != null) NowPlayingChip(title: c.nowPlaying!, onTap: () => showMusicSheet(context, c)),
                  const Spacer(),
                  if (c.calcOn)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xAA3B1A00), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x88FFC861))),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.calculate_rounded, size: 14, color: AppColors.gold),
                        SizedBox(width: 4),
                        Text('Calculator on', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.gold)),
                      ]),
                    ),
                ]),
              ),
            if (c.pkRunning) PkBar(pk: c.pk!),
            // seats
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
              child: _seatGrid(context, c, me),
            ),
            // chat lines
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: c.lines.length,
                itemBuilder: (_, i) {
                  final l = c.lines[i];
                  final u = l.user;
                  return u == null ? _LineView(line: l) : GestureDetector(onTap: () => _userMenu(context, c, u), child: _LineView(line: l));
                },
              ),
            ),
            // bottom bar
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Row(children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => _openChat(c),
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(21), border: Border.all(color: Colors.white12)),
                      child: const Row(children: [
                        Icon(Icons.chat_bubble_rounded, size: 18, color: AppColors.zari),
                        SizedBox(width: 6),
                        Expanded(child: Text('Chat', maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(color: Colors.white70, fontSize: 13.5))),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (c.mySeat == null && c.micApproval && !c.isAdmin)
                  _RoundBtn(
                    icon: Icons.back_hand_rounded,
                    color: c.micRequested ? const Color(0xFF16A34A) : Colors.white12,
                    tooltip: c.micRequested ? 'Cancel mic request' : 'Request the mic',
                    onTap: () async {
                      final e = c.micRequested ? await c.cancelMicRequest() : await c.requestMic();
                      if (context.mounted) toast(context, e ?? (c.micRequested ? 'Request sent. An admin will let you in.' : 'Request cancelled'));
                    },
                  ),
                if (c.mySeat != null)
                  _RoundBtn(
                    icon: c.micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                    color: c.micOn ? const Color(0xFF16A34A) : const Color(0xFFB91C1C),
                    tooltip: c.micOn ? 'Turn mic off' : 'Turn mic on',
                    onTap: () async {
                      final e = await c.toggleMic();
                      if (context.mounted) toast(context, e ?? (c.micOn ? 'Mic on' : 'Mic off'));
                    },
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
          if (c.tod != null)
            Positioned.fill(child: TodOverlay(key: ValueKey(c.todNonce), data: c.tod!, seats: c.visibleSeats, onClose: c.closeTod)),
        ]),
        ),
        ]),
      ),
    );
  }

  Widget _miniBtn(IconData icon, Color color, String tip, VoidCallback onTap) => Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 28,
            height: 28,
            margin: const EdgeInsets.only(left: 4),
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black26, border: Border.all(color: color.withValues(alpha: 0.6))),
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      );

  /// 5 seats: a big host seat on top and four below. 10 and 15: rows of five.
  Widget _seatGrid(BuildContext context, RoomController c, AppUser? me) {
    final seats = c.visibleSeats;
    final count = c.seatCount;
    return LayoutBuilder(builder: (_, box) {
      final cell = box.maxWidth / 5;
      final avatar = count <= 5 ? 58.0 : count <= 10 ? 54.0 : 50.0;
      Widget seat(Seat s, double size, double width) => SizedBox(
            width: width,
            child: _teamRing(
              c.pkRunning ? RoomController.teamOfSeat(s.no, count) : null,
              _SeatView(
                seat: s,
                size: size,
                speaking: s.user != null && !s.muted && c.speaking.contains(s.user!.id),
                sticker: s.user == null ? null : c.stickers[s.user!.id],
                reaction: c.reactions[s.no],
                calc: c.calcOn && s.user != null ? c.calcFor(s.user) : null,
                onTap: () => _seatMenu(context, c, s, me),
              ),
            ),
          );
      if (count <= 5 && seats.isNotEmpty) {
        return Column(children: [
          seat(seats.first, 72, cell * 1.6),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [for (final s in seats.skip(1)) seat(s, avatar, cell)]),
        ]);
      }
      return Wrap(
        alignment: WrapAlignment.center,
        runSpacing: count <= 10 ? 10 : 4,
        children: [for (final s in seats) seat(s, avatar, cell)],
      );
    });
  }

  /// Typing opens a full-width box above the keyboard.
  Future<void> _openChat(RoomController c) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(10, 10, 6, 10 + MediaQuery.of(sheet).viewInsets.bottom),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _chat,
              autofocus: true,
              maxLength: 300,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) async {
                await _send(c);
                if (_chat.text.isEmpty && sheet.mounted) Navigator.pop(sheet);
              },
              decoration: const InputDecoration(hintText: 'Say something nice...', counterText: '', isDense: true),
            ),
          ),
          IconButton(
            tooltip: 'Send',
            icon: const Icon(Icons.send_rounded, color: AppColors.zari),
            onPressed: () async {
              await _send(c);
              if (_chat.text.isEmpty && sheet.mounted) Navigator.pop(sheet);
            },
          ),
        ]),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
            child: Wrap(spacing: 4, runSpacing: 10, alignment: WrapAlignment.start, children: [
              if (c.mySeat != null) _tile(sheet, 'react', Icons.add_reaction_rounded, 'React', const Color(0xFFF59E0B)),
              _tile(sheet, 'music', Icons.library_music_rounded, 'Music', const Color(0xFFEC4899)),
              _tile(sheet, 'board', Icons.emoji_events_rounded, 'Ranking', const Color(0xFFEAB308)),
              _tile(sheet, 'wall', Icons.redeem_rounded, 'Gift wall', const Color(0xFFDB2777)),
              if (room['diceOn'] == true) _tile(sheet, 'dice', Icons.casino_rounded, 'Dice', const Color(0xFF3B82F6)),
              if (c.isAdmin) _tile(sheet, 'tod', Icons.style_rounded, 'Truth or Dare', const Color(0xFF8B5CF6)),
              if (c.isAdmin) _tile(sheet, 'pk', Icons.sports_kabaddi_rounded, c.pkRunning ? 'PK (live)' : 'PK battle', const Color(0xFFEF4444)),
              if (c.isAdmin) _tile(sheet, 'calc', Icons.calculate_rounded, c.calcOn ? 'Calculator off' : 'Calculator', const Color(0xFFF97316)),
              if (c.isAdmin) _tile(sheet, 'queue', Icons.back_hand_rounded, 'Mic requests', const Color(0xFF16A34A)),
              if (c.isAdmin) _tile(sheet, 'clearchat', Icons.cleaning_services_rounded, 'Clear chat', const Color(0xFF0EA5E9)),
              if (c.isAdmin) _tile(sheet, 'muteall', Icons.mic_off_rounded, 'Mute all mics', const Color(0xFFB91C1C)),
              if (c.isAdmin) _tile(sheet, 'unmuteall', Icons.mic_rounded, 'Unmute all', const Color(0xFF0D9488)),
              if (c.isAdmin) _tile(sheet, 'settings', Icons.tune_rounded, 'Settings', const Color(0xFF64748B)),
            ]),
          ),
        ]),
      ),
    );
    if (!context.mounted || pick == null) return;
    if (pick == 'dice') {
      final e = await c.rollDice();
      if (e != null && context.mounted) toast(context, e);
    } else if (pick == 'react') {
      showReactionPicker(context, c);
    } else if (pick == 'music') {
      showMusicSheet(context, c);
    } else if (pick == 'board') {
      showRoomBoard(context, c);
    } else if (pick == 'wall') {
      showRoomBoard(context, c, tab: 1);
    } else if (pick == 'tod') {
      showTodMenu(context, c);
    } else if (pick == 'calc') {
      final e = await c.setCalc(!c.calcOn);
      if (context.mounted) toast(context, e ?? (c.calcOn ? 'Seat calculator is on. Scores start from zero.' : 'Seat calculator is off'));
    } else if (pick == 'clearchat') {
      if (!await _confirm(context, 'Clear the chat?', 'All messages disappear for everyone in the room.', 'Clear')) return;
      final e = await c.clearChat();
      if (e != null && context.mounted) toast(context, e);
    } else if (pick == 'muteall' || pick == 'unmuteall') {
      final e = await c.setAllMics(pick == 'muteall');
      if (context.mounted) toast(context, e ?? (pick == 'muteall' ? 'All mics are off' : 'All mics are back on'));
    } else if (pick == 'queue') {
      showMicQueueSheet(context, c);
    } else if (pick == 'pk') {
      _pkMenu(context, c);
    } else if (pick == 'settings') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoomSettingsScreen()));
    }
  }

  Widget _tile(BuildContext sheet, String id, IconData icon, String label, Color color) => SizedBox(
        width: 78,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.pop(sheet, id),
          child: Column(children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color, color.withValues(alpha: 0.6)]),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3))],
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      );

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
            Text(_pkTeamsText(c.seatCount), style: const TextStyle(color: AppColors.muted)),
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

  /// Kick out, mute in chat and block: for staff, on people below their rank.
  List<(String, IconData, Future<void> Function())> _modActions(BuildContext context, RoomController c, AppUser u) => [
        ('Kick out of the room', Icons.exit_to_app_rounded, () => _kickOut(context, c, u)),
        ('Mute in chat', Icons.speaker_notes_off_rounded, () => _silence(context, c, u)),
        ('Block from room', Icons.block, () async {
          final ok = await _confirm(context, 'Block ${u.name}?', 'They are removed and cannot come back until someone unblocks them in room settings.', 'Block');
          if (!ok) return;
          final e = await c.blockUser(u);
          if (context.mounted) toast(context, e ?? '${u.name} is blocked');
        }),
      ];

  Future<bool> _confirm(BuildContext context, String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)), onPressed: () => Navigator.pop(d, true), child: Text(yes)),
          ],
        ),
      ) ==
      true;

  Future<int?> _pickTime(BuildContext context, String title, List<(int, String)> options) => showModalBottomSheet<int>(
        context: context,
        backgroundColor: AppColors.surface,
        builder: (sheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 6), child: Text(title, style: display(18))),
            for (final o in options) ListTile(leading: const Icon(Icons.timer_outlined), title: Text(o.$2), onTap: () => Navigator.pop(sheet, o.$1)),
          ]),
        ),
      );

  Future<void> _kickOut(BuildContext context, RoomController c, AppUser u) async {
    final m = await _pickTime(context, 'Kick ${u.name} out for', const [(10, '10 minutes'), (30, '30 minutes'), (60, '1 hour'), (1440, '1 day')]);
    if (m == null) return;
    final e = await c.kickOut(u, m);
    if (context.mounted) toast(context, e ?? '${u.name} was kicked out');
  }

  Future<void> _silence(BuildContext context, RoomController c, AppUser u) async {
    final m = await _pickTime(context, 'Mute ${u.name} in chat for', const [(10, '10 minutes'), (30, '30 minutes'), (60, '1 hour'), (1440, '1 day'), (0, 'Let them chat again')]);
    if (m == null) return;
    final e = await c.silence(u, m);
    if (context.mounted) toast(context, e ?? (m == 0 ? '${u.name} can chat again' : '${u.name} is muted in chat'));
  }

  /// Tap a name in the chat: gift, invite to the mic, or moderate.
  void _userMenu(BuildContext context, RoomController c, AppUser u) {
    final me = context.read<Session>().me;
    if (u.id == me?.id) return;
    final onSeat = c.seats.any((s) => s.user?.id == u.id);
    final actions = <(String, IconData, Future<void> Function())>[
      ('Send gift', Icons.card_giftcard, () async => showGiftSheet(context, c, preselect: u)),
      if (c.isAdmin && !onSeat)
        ('Invite to the mic', Icons.mic_external_on_rounded, () async {
          final e = await c.inviteToMic(u.sid);
          if (context.mounted) toast(context, e ?? 'Invite sent');
        }),
      if (c.isAdmin && u.id != asInt((c.room['owner'] as Map?)?['id'])) ..._modActions(context, c, u),
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface2,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: FramedAvatar(user: u, size: 44),
            title: Text(u.name, style: TextStyle(color: nameColor(u), fontWeight: FontWeight.w800)),
            subtitle: TagsAndId(user: u),
          ),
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

  String _pkTeamsText(int count) {
    final half = count ~/ 2;
    return 'Seats 1 to $half are the Red team, seats ${half + 1} to ${half * 2} the Blue team. The team whose players get more gifts wins.';
  }

  void _seatMenu(BuildContext context, RoomController c, Seat s, AppUser? me) {
    final mine = s.user != null && s.user!.id == me?.id;
    final actions = <(String, IconData, Future<void> Function())>[];
    Future<void> act(String a) async {
      final err = await c.seatAction(s.no, a);
      if (err != null && context.mounted) toast(context, err);
    }

    Future<void> run(Future<String?> Function() f) async {
      final err = await f();
      if (err != null && context.mounted) toast(context, err);
    }

    if (s.user == null) {
      final mustAsk = c.micApproval && !c.isAdmin;
      if (mustAsk && c.mySeat == null) {
        actions.add(c.micRequested
            ? ('Cancel my mic request', Icons.cancel_outlined, () => run(c.cancelMicRequest))
            : ('Request the mic', Icons.back_hand_rounded, () async {
                final e = await c.requestMic();
                if (context.mounted) toast(context, e ?? 'Request sent. An admin will let you in.');
              }));
      } else if (!s.locked || c.isAdmin) {
        actions.add(('Take seat ${s.no}', Icons.mic, () => act('take')));
      }
      if (c.isAdmin) {
        actions.add(('Invite someone here', Icons.person_add_alt_1, () => inviteToSeat(context, c, s.no)));
        actions.add(s.locked ? ('Unlock seat', Icons.lock_open, () => act('unlock')) : ('Lock seat', Icons.lock, () => act('lock')));
      }
    } else if (mine) {
      actions.add(c.micOn
          ? ('Turn my mic off', Icons.mic_off_rounded, () => run(c.toggleMic))
          : ('Turn my mic on', Icons.mic_rounded, () => run(c.toggleMic)));
      actions.add(('React', Icons.add_reaction_rounded, () => showReactionPicker(context, c)));
      actions.add(('Play music', Icons.library_music_rounded, () => showMusicSheet(context, c)));
      actions.add(('Leave seat', Icons.logout, () => act('leave')));
    } else {
      actions.add(('Send gift', Icons.card_giftcard, () async => showGiftSheet(context, c, preselect: s.user)));
      if (c.canModerate(s.user!)) {
        actions.add(s.muted ? ('Turn their mic on', Icons.mic_rounded, () => act('unmute')) : ('Turn their mic off', Icons.mic_off_rounded, () => act('mute')));
        actions.add(('Remove from seat', Icons.person_remove, () => act('kick')));
        actions.addAll(_modActions(context, c, s.user!));
      }
    }
    if (actions.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface2,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (s.user != null)
            ListTile(
              leading: FramedAvatar(user: s.user!, size: 44),
              title: Text(s.user!.name, style: TextStyle(color: nameColor(s.user!), fontWeight: FontWeight.w800)),
              subtitle: TagsAndId(user: s.user!, roomRole: s.user!.roomRole),
            ),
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
            _RoomCover(cover: r['cover'] as String?, owner: owner, size: 80),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((r['title'] ?? '') as String, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFFFFB86B))),
                const SizedBox(height: 4),
                Text('${r['country']} · Room ID: ${r['rid']}', style: const TextStyle(color: Color(0xFFC9BFF0))),
                const SizedBox(height: 6),
                Row(children: [
                  RoomLevelBadge(level: asInt(r['level'])),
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
                  Text(owner.name, style: TextStyle(fontWeight: FontWeight.w800, color: nameColor(owner))),
                  TagsAndId(user: owner, roomRole: 'owner'),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => showRoomBoard(context, c),
                icon: const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFC94A)),
                label: const Text('Top supporters'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => showRoomBoard(context, c, tab: 1),
                icon: const Icon(Icons.redeem_rounded, color: Color(0xFFFF7AB6)),
                label: const Text('Gift wall'),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          const Text('Room notice', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.gold)),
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
  const _SeatView({required this.seat, required this.speaking, required this.onTap, this.sticker, this.reaction, this.calc, this.size = 50});
  final Seat seat;
  final bool speaking;
  final (String, int)? sticker;
  final (String, int)? reaction;
  final int? calc;
  final double size;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final u = seat.user;
    final auraColor = u == null || u.svipLevel == 0 ? AppColors.firozi : svipFrameColors[(u.svipLevel - 1).clamp(0, 7)][1];
    return Pressable(
      onTap: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SpeakingAura(
          active: speaking && !reduceMotion(context),
          size: size,
          color: auraColor,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            if (u != null)
              FramedAvatar(user: u, size: size)
            else
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: seat.locked ? AppColors.surface : AppColors.raised.withValues(alpha: 0.85),
                  border: Border.all(color: seat.locked ? const Color(0xFF3A2F70) : AppColors.zari.withAlpha(140), width: 1.5),
                ),
                child: Icon(seat.locked ? Icons.lock_rounded : Icons.mic_none_rounded, size: size * 0.4, color: seat.locked ? AppColors.muted : AppColors.zari),
              ),
            if (u != null && seat.muted)
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: seat.mutedByAdmin ? const Color(0xFF7F1D1D) : const Color(0xFFDC2626),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Icon(seat.mutedByAdmin ? Icons.lock_rounded : Icons.mic_off_rounded, size: 11, color: Colors.white),
                ),
              ),
            if (sticker != null)
              Positioned(left: -6, right: -6, top: -10, child: Center(child: StickerPop(key: ValueKey(sticker!.$2), emoji: sticker!.$1, size: size * 0.88))),
            if (reaction != null)
              Positioned(left: -10, right: -10, top: -6, child: Center(child: ReactionPop(key: ValueKey(reaction!.$2), emoji: reactionEmoji(reaction!.$1), size: size * 0.7))),
          ]),
        ),
        Text(u?.name ?? '${seat.no}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: u != null ? FontWeight.w700 : FontWeight.w500, color: u != null ? nameColor(u) : AppColors.muted)),
        if (calc != null) Padding(padding: const EdgeInsets.only(top: 1), child: CalcPill(coins: calc!)),
      ]),
    );
  }
}

/// The room cover photo, or the owner's picture when there is none.
class _RoomCover extends StatelessWidget {
  const _RoomCover({required this.cover, required this.owner, required this.size});
  final String? cover;
  final AppUser owner;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = cover;
    if (c == null || c.isEmpty) return Avatar(user: owner, size: size, square: true, ring: const Color(0xFFFFE7A3));
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(size * 0.22), border: Border.all(color: const Color(0xFFFFE7A3), width: 2)),
      clipBehavior: Clip.antiAlias,
      child: Image.network(absUrl(c), fit: BoxFit.cover, errorBuilder: (_, __, ___) => Avatar(user: owner, size: size, square: true)),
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
          if (u != null) WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(right: 4), child: UserTags(user: u, compact: true))),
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
