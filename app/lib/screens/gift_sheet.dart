import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/room_controller.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/art.dart';
import 'me_screen.dart';
import '../widgets/fx.dart';
import '../widgets/gift_fx.dart';

Future<void> showGiftSheet(BuildContext context, RoomController room, {AppUser? preselect}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1B1530),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _GiftSheet(room: room, preselect: preselect),
  );
}

class _GiftSheet extends StatefulWidget {
  const _GiftSheet({required this.room, this.preselect});
  final RoomController room;
  final AppUser? preselect;
  @override
  State<_GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<_GiftSheet> {
  List<Gift> _gifts = [];
  String _tab = 'hot';
  int _gift = 0;
  int _qty = 1;
  final Set<int> _to = {};
  bool _busy = false;

  List<AppUser> get _targets {
    final me = context.read<Session>().me?.id;
    final list = <AppUser>[];
    final owner = AppUser.fromJson(Map<String, dynamic>.from(widget.room.room['owner'] as Map));
    if (owner.id != me) list.add(owner);
    for (final s in widget.room.seats) {
      final u = s.user;
      if (u != null && u.id != me && !list.any((x) => x.id == u.id)) list.add(u);
    }
    final p = widget.preselect;
    if (p != null && !list.any((x) => x.id == p.id)) list.insert(0, p);
    return list;
  }

  @override
  void initState() {
    super.initState();
    if (widget.preselect != null) _to.add(widget.preselect!.sid);
    context.read<Session>().api.get('/gifts').then((res) {
      if (!mounted) return;
      setState(() => _gifts = (res['gifts'] as List).map((e) => Gift.fromJson(Map<String, dynamic>.from(e as Map))).toList());
    });
  }

  Future<void> _send() async {
    if (_to.isEmpty) {
      toast(context, 'Kisi ko chunein');
      return;
    }
    final s = context.read<Session>();
    setState(() => _busy = true);
    try {
      final res = await s.api.post('/gifts/send', {'giftId': _gifts[_gift].id, 'qty': _qty, 'toSids': _to.toList(), 'rid': widget.room.rid});
      s.setCoins(asInt(res['coins']));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final coins = context.watch<Session>().me?.coins ?? 0;
    final targets = _targets;
    final total = _gifts.isEmpty ? 0 : _gifts[_gift].price * _qty * (_to.isEmpty ? 1 : _to.length);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 64,
            child: Row(children: [
              const Text('Bhejein:', style: TextStyle(color: AppColors.muted)),
              const SizedBox(width: 8),
              Expanded(
                child: targets.isEmpty
                    ? const Text('Seat par koi nahi', style: TextStyle(color: AppColors.muted))
                    : ListView(scrollDirection: Axis.horizontal, children: [
                        for (final u in targets)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: () => setState(() => _to.contains(u.sid) ? _to.remove(u.sid) : _to.add(u.sid)),
                              child: Column(children: [
                                AnimatedOpacity(opacity: _to.contains(u.sid) ? 1 : 0.55, duration: const Duration(milliseconds: 150), child: Avatar(user: u, size: 40, ring: _to.contains(u.sid) ? AppColors.zari : Colors.transparent)),
                                SizedBox(width: 50, child: Text(u.name, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10))),
                              ]),
                            ),
                          ),
                      ]),
              ),
            ]),
          ),
          const SizedBox(height: 4),
          Row(children: [
            for (final t in const [('hot', 'Hot'), ('love', 'Pyar'), ('royal', 'Shahi'), ('lucky', 'Lucky')])
              if (_gifts.any((g) => g.tab == t.$1))
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _tab = t.$1;
                      _gift = _gifts.indexWhere((g) => g.tab == t.$1);
                    }),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(t.$2, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: _tab == t.$1 ? AppColors.zari : AppColors.muted)),
                      AnimatedContainer(duration: const Duration(milliseconds: 200), margin: const EdgeInsets.only(top: 3), height: 3, width: _tab == t.$1 ? 18 : 0, decoration: BoxDecoration(color: AppColors.zari, borderRadius: BorderRadius.circular(2))),
                    ]),
                  ),
                ),
          ]),
          const SizedBox(height: 8),
          if (_gifts.isEmpty)
            const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
          else
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.8,
              children: [
                for (var i = 0; i < _gifts.length; i++)
                  if (_gifts[i].tab == _tab)
                  Pressable(
                    onTap: () => setState(() => _gift = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      decoration: BoxDecoration(
                        color: i == _gift ? AppColors.raised : AppColors.surface2,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: i == _gift ? AppColors.zari : Colors.transparent, width: 1.5),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        AnimatedScale(scale: i == _gift ? 1.18 : 1, duration: const Duration(milliseconds: 180), curve: Curves.easeOutBack, child: GiftIcon(id: _gifts[i].id, size: 50)),
                        const SizedBox(height: 4),
                        Text(_gifts[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          const CoinIcon(size: 12),
                          const SizedBox(width: 2),
                          Text(fmt(_gifts[i].price), style: const TextStyle(fontSize: 11, color: AppColors.gold)),
                        ]),
                      ]),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Row(children: [
            const CoinIcon(size: 18),
            const SizedBox(width: 4),
            Text(fmt(coins), style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
            TextButton(
              onPressed: () {
                final nav = Navigator.of(context);
                nav.pop();
                nav.push(MaterialPageRoute(builder: (_) => const WalletScreen()));
              },
              child: const Text('Recharge', style: TextStyle(color: AppColors.coral)),
            ),
            const Spacer(),
            for (final q in [1, 10, 99])
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ChoiceChip(label: Text('x$q'), selected: _qty == q, onSelected: (_) => setState(() => _qty = q)),
              ),
          ]),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _busy || _gifts.isEmpty ? null : _send,
            style: FilledButton.styleFrom(backgroundColor: AppColors.mehndi, foregroundColor: Colors.white),
            child: Text('Send · ${fmt(total)} coins'),
          ),
        ]),
      ),
    );
  }
}
