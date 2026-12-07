import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/decor.dart';

/// Dukaan: avatar frames and entry rides, bought for 7/15/30 days.
class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  Map<String, dynamic>? data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.get('/store');
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  List<Map<String, dynamic>> _list(String k) => ((data?[k] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Map<String, dynamic>? _owned(String kind, String id) {
    for (final m in _list('mine')) {
      if (m['kind'] == kind && m['itemId'] == id) return m;
    }
    return null;
  }

  String? _equipped(String kind) => (data?['equipped'] as Map?)?[kind] as String?;

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me!;
    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Dukaan'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(child: Row(children: [const Icon(Icons.monetization_on, color: AppColors.zari, size: 18), const SizedBox(width: 4), Text(fmt(me.coins), style: display(16, color: AppColors.zari))])),
            ),
          ],
          bottom: const TabBar(indicatorColor: AppColors.zari, labelColor: AppColors.zari, unselectedLabelColor: AppColors.muted, tabs: [Tab(text: 'Frames'), Tab(text: 'Entry sawari')]),
        ),
        body: data == null
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                if ((data!['discount'] as num? ?? 0) > 0)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF8E1C2E), Color(0xFFD3203A)]), borderRadius: BorderRadius.circular(14)),
                    child: Text('SVIP chhoot: har cheez ${((data!['discount'] as num) * 100).round()}% sasti', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFFFE58A))),
                  ),
                Expanded(
                  child: TabBarView(children: [
                    _grid('frame', _list('frames'), me),
                    _grid('ride', _list('rides'), me),
                  ]),
                ),
              ]),
      ),
    );
  }

  Widget _grid(String kind, List<Map<String, dynamic>> items, AppUser me) => RefreshIndicator(
        onRefresh: _load,
        color: AppColors.zari,
        child: GridView.builder(
          padding: const EdgeInsets.all(14),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.78),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final it = items[i];
            final id = '${it['id']}';
            final owned = _owned(kind, id);
            final on = _equipped(kind) == id && owned != null;
            final colors = kind == 'frame' ? (frameLooks[id]?.colors ?? const [AppColors.raised, AppColors.zari]) : (rideLooks[id]?.colors ?? const [AppColors.raised, AppColors.zari]);
            return InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _detail(kind, it, me),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [colors[0].withAlpha(90), AppColors.surface]),
                  border: Border.all(color: on ? AppColors.zari : colors[0].withAlpha(120), width: on ? 2 : 1),
                ),
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: on
                        ? const Pill('Pehna hua', color: AppColors.zari, fg: Color(0xFF2A1A00))
                        : owned != null
                            ? Pill('${_daysLeft(owned)} din', color: AppColors.firozi)
                            : const SizedBox(height: 18),
                  ),
                  Expanded(child: Center(child: _preview(kind, id, me, 64, i))),
                  Text('${it['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: display(16)),
                  const SizedBox(height: 2),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.monetization_on, color: AppColors.zari, size: 14),
                    const SizedBox(width: 3),
                    Text('${fmt(_price(it, 7))} / 7 din', style: const TextStyle(color: AppColors.zari, fontWeight: FontWeight.w700, fontSize: 12)),
                  ]),
                ]),
              ),
            );
          },
        ),
      );

  int _daysLeft(Map<String, dynamic> owned) => ((asInt(owned['untilMs']) - DateTime.now().millisecondsSinceEpoch) / 86400000).ceil().clamp(0, 999);

  int _price(Map<String, dynamic> it, int days) {
    final disc = (data?['discount'] as num? ?? 0).toDouble();
    return (asInt(it['price']) * days / 7 * (1 - disc)).round();
  }

  Widget _preview(String kind, String id, AppUser me, double size, int i) => kind == 'frame'
      ? DecorFrame(frameId: id, size: size, child: Avatar(user: me, size: size))
      : Bobbing(delay: i * 0.17, child: Text(rideLooks[id]?.emoji ?? '✨', style: TextStyle(fontSize: size, shadows: [Shadow(color: rideLooks[id]?.colors[1] ?? AppColors.zari, blurRadius: 16)])));

  Future<void> _detail(String kind, Map<String, dynamic> it, AppUser me) async {
    final id = '${it['id']}';
    final days = ((data?['days'] as List?) ?? const [7, 15, 30]).map(asInt).toList();
    var sel = days.first;
    var busy = false;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) {
          final owned = _owned(kind, id);
          final on = _equipped(kind) == id && owned != null;
          final price = _price(it, sel);
          Future<void> run(Future<Map<String, dynamic>> Function() call, String ok) async {
            setS(() => busy = true);
            try {
              await call();
              await _load();
              if (mounted) await context.read<Session>().refresh();
              if (c.mounted) Navigator.pop(c);
              if (mounted) toast(context, ok);
            } catch (e) {
              if (mounted) toast(context, '$e');
              setS(() => busy = false);
            }
          }

          final api = context.read<Session>().api;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(c).padding.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: 150, child: Center(child: _preview(kind, id, me, 104, 0))),
              Text('${it['name']}', textAlign: TextAlign.center, style: display(24)),
              if (owned != null) Text('Aap ke paas: ${_daysLeft(owned)} din baqi', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.firozi)),
              const SizedBox(height: 14),
              if (kind == 'ride')
                OutlinedButton.icon(
                  onPressed: () => _playEntry(me, id),
                  icon: const Icon(Icons.play_circle),
                  label: const Text('Entry dekhein'),
                ),
              const SizedBox(height: 10),
              Row(children: [
                for (final d in days)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        selected: sel == d,
                        onSelected: (_) => setS(() => sel = d),
                        label: SizedBox(width: double.infinity, child: Text('$d din', textAlign: TextAlign.center)),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: busy || me.coins < price ? null : () => run(() => api.post('/store/buy', {'kind': kind, 'itemId': id, 'days': sel}), 'Mil gaya aur pehan liya'),
                child: Text(me.coins < price ? 'Gold kam hai (${fmt(price)})' : '${owned != null ? 'Barhayein' : 'Kharidein'} · ${fmt(price)} gold'),
              ),
              if (owned != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: busy ? null : () => run(() => api.post('/store/equip', {'kind': kind, 'itemId': on ? null : id}), on ? 'Utar diya' : 'Pehan liya'),
                  child: Text(on ? 'Utarein' : 'Pehnein'),
                ),
              ],
            ]),
          );
        },
      ),
    );
  }

  /// Plays the entry banner once over the screen so the buyer can see it.
  Future<void> _playEntry(AppUser me, String rideId) async {
    final demo = AppUser(id: me.id, sid: me.sid, name: me.name, avatar: me.avatar, svipLevel: me.svipLevel, queen: me.queen, frame: me.frame, ride: rideId);
    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Entry',
      barrierColor: Colors.black54,
      transitionDuration: Duration.zero,
      pageBuilder: (c, _, __) => _EntryDemo(user: demo),
    );
  }
}

class _EntryDemo extends StatefulWidget {
  const _EntryDemo({required this.user});
  final AppUser user;
  @override
  State<_EntryDemo> createState() => _EntryDemoState();
}

class _EntryDemoState extends State<_EntryDemo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200));

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return Material(
      type: MaterialType.transparency,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: AnimatedBuilder(animation: _c, builder: (_, __) => RideEntry(user: widget.user, t: _c.value, width: w)),
        ),
      ),
    );
  }
}
