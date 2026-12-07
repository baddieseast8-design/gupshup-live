import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Super Admin / BD / Agency center. The server decides what each role can see.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final role = context.watch<Session>().me?.role ?? '';
    final title = role == 'superadmin' ? 'Super Admin Center' : role == 'manager' ? 'Manager Center' : role == 'bd' ? 'BD Center' : 'Agency Center';
    final child = role == 'superadmin' ? 'Team member' : role == 'manager' ? 'BD' : role == 'bd' ? 'Agency' : 'Host';
    return Scaffold(
      backgroundColor: AppColors.adminBg,
      appBar: AppBar(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _GoldCard(children: [
          _row(context, Icons.bar_chart, '$title data', const _StatsScreen()),
          _row(context, Icons.groups, 'Mere ${child}s', _MembersScreen(childLabel: child)),
          _row(context, Icons.card_giftcard, 'Send Welcome Gift', const WelcomeGiftScreen()),
          if (role == 'superadmin') _row(context, Icons.paid, 'Coins reward dein', const _RewardScreen()),
        ]),
        const SizedBox(height: 12),
        Text(
          role == 'superadmin'
              ? 'Aap ki team: Manager → BD → Agency → Host. Sawal ya masle ke liye apne Official ko Messages mein likhein.'
              : role == 'manager'
                  ? 'Manager BD banata hai. BD agencies, aur agencies hosts banati hain.'
                  : 'Salary slips Kamai center mein milti hain.',
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ]),
    );
  }

  Widget _row(BuildContext context, IconData icon, String label, Widget page) => ListTile(
        leading: CircleAvatar(backgroundColor: const Color(0xFF6D28D9), child: Icon(icon, color: const Color(0xFFE8B64C))),
        title: Text(label, style: const TextStyle(fontSize: 16)),
        trailing: const Icon(Icons.chevron_right, color: Color(0xFFE8B64C)),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
      );
}

class _GoldCard extends StatelessWidget {
  const _GoldCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: AppColors.adminCard, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.adminBorder, width: 1.5)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      );
}

class _StatsScreen extends StatefulWidget {
  const _StatsScreen();
  @override
  State<_StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<_StatsScreen> {
  bool _last = false;
  Map<String, dynamic>? _data;

  static const _labels = {
    'weeklyGold': 'Weekly gold',
    'weeklyDiamonds': 'Weekly diamonds',
    'totalBDs': 'Kul BDs',
    'totalAgencies': 'Kul agencies',
    'totalHosts': 'Kul hosts',
    'hostsMicOver0': 'Hosts jin ka mic time > 0 min',
    'hostsWithDiamondGifts': 'Hosts jin ko diamond gifts mile',
    'newHosts': 'Naye hosts jo agency mein aaye',
    'newHostsMicOver1h': 'Naye hosts, mic time > 1 ghanta',
    'newHostReward': 'Naye host reward (coins)',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _data = null);
    final res = await context.read<Session>().api.get('/admin/stats', {'period': _last ? 'last' : 'current'});
    if (mounted) setState(() => _data = res);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final stats = d == null ? <String, dynamic>{} : Map<String, dynamic>.from(d['stats'] as Map);
    return Scaffold(
      backgroundColor: AppColors.adminBg,
      appBar: AppBar(title: const Text('Data')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: TextButton(onPressed: () { _last = false; _load(); }, child: Text('Current billing period', style: TextStyle(fontWeight: FontWeight.w800, color: !_last ? const Color(0xFFFFD34D) : AppColors.muted)))),
          Expanded(child: TextButton(onPressed: () { _last = true; _load(); }, child: Text('Last billing period', style: TextStyle(fontWeight: FontWeight.w800, color: _last ? const Color(0xFFFFD34D) : AppColors.muted)))),
        ]),
        if (d == null)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
        else ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(color: const Color(0xFF43307A), borderRadius: BorderRadius.circular(20)),
            child: Text('${d['period']} (${d['timezone']})', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 12),
          _GoldCard(children: [
            for (final e in stats.entries)
              ListTile(
                title: Text(_labels[e.key] ?? e.key),
                trailing: Text(fmt(asInt(e.value)), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFFFFD34D))),
              ),
          ]),
          if (stats.containsKey('newHostReward'))
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Har qualified naye host par 500 coins, haftay mein zyada se zyada 150,000.', style: TextStyle(color: Color(0xFFFFE58A), fontWeight: FontWeight.w700)),
            ),
        ],
      ]),
    );
  }
}

class _MembersScreen extends StatefulWidget {
  const _MembersScreen({required this.childLabel});
  final String childLabel;
  @override
  State<_MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<_MembersScreen> {
  List<AppUser> _list = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await context.read<Session>().api.get('/admin/members');
    if (mounted) setState(() => _list = (res['members'] as List).map((e) => AppUser.fromJson(Map<String, dynamic>.from(e as Map))).toList());
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return Scaffold(
      backgroundColor: AppColors.adminBg,
      appBar: AppBar(title: Text('Mere ${widget.childLabel}s')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.person_add),
        label: Text('${widget.childLabel} banayein'),
        onPressed: () async {
          final t = TextEditingController();
          final isSa = context.read<Session>().me?.role == 'superadmin';
          var pick = 'bd';
          final v = await showDialog<String>(
            context: context,
            builder: (c) => StatefulBuilder(
              builder: (c, setD) => AlertDialog(
                title: const Text('User ki SID'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(controller: t, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'SID')),
                  if (isSa) ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, children: [
                      for (final r in const [('manager', 'Manager'), ('bd', 'BD'), ('agency', 'Agency')])
                        ChoiceChip(label: Text(r.$2), selected: pick == r.$1, onSelected: (_) => setD(() => pick = r.$1)),
                    ]),
                  ],
                ]),
                actions: [FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Add'))],
              ),
            ),
          );
          final sid = int.tryParse(v ?? '');
          if (sid == null) return;
          try {
            await api.post('/admin/members', {'sid': sid, if (isSa) 'role': pick});
            await _load();
          } catch (e) {
            if (context.mounted) toast(context, e.toString());
          }
        },
      ),
      body: _list.isEmpty
          ? const Center(child: Text('Abhi koi nahi', style: TextStyle(color: AppColors.muted)))
          : ListView(children: [
              for (final u in _list)
                ListTile(
                  leading: Avatar(user: u),
                  title: Text(u.name),
                  subtitle: Text('SID ${u.sid} · ${const {'manager': 'Manager', 'bd': 'BD', 'agency': 'Agency', 'host': 'Host'}[u.role] ?? u.role}'),
                  trailing: IconButton(
                    tooltip: 'Hatayein',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () async {
                      await api.delete('/admin/members/${u.sid}');
                      await _load();
                    },
                  ),
                ),
            ]),
    );
  }
}

class _RewardScreen extends StatefulWidget {
  const _RewardScreen();
  @override
  State<_RewardScreen> createState() => _RewardScreenState();
}

class _RewardScreenState extends State<_RewardScreen> {
  final _sid = TextEditingController();
  final _coins = TextEditingController();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.adminBg,
        appBar: AppBar(title: const Text('Coins reward')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _sid, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'User SID')),
          const SizedBox(height: 12),
          TextField(controller: _coins, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Coins')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await context.read<Session>().api.post('/admin/reward', {'toSid': int.parse(_sid.text), 'coins': int.parse(_coins.text)});
                if (context.mounted) toast(context, 'Reward bhej diya');
              } catch (e) {
                if (context.mounted) toast(context, e.toString());
              }
            },
            child: const Text('Bhejein'),
          ),
        ]),
      );
}

class WelcomeGiftScreen extends StatefulWidget {
  const WelcomeGiftScreen({super.key});
  @override
  State<WelcomeGiftScreen> createState() => _WelcomeGiftScreenState();
}

class _WelcomeGiftScreenState extends State<WelcomeGiftScreen> {
  final _to = TextEditingController();
  Map<String, dynamic>? _info;
  int _days = 7;
  String _kind = 'svip';
  int _level = 4;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await context.read<Session>().api.get('/admin/welcome-gift');
    if (mounted) setState(() => _info = res);
  }

  int get _cost {
    final per = Map<String, dynamic>.from(_info!['perDay'] as Map);
    if (_kind == 'svip') return asInt((per['svip'] as List)[_level - 1]) * _days;
    return asInt(per[_kind]) * _days;
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      backgroundColor: AppColors.adminBg,
      appBar: AppBar(title: const Text('Send Welcome Gift')),
      body: info == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Aap ki SID', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
              _box('${info['sid']}'),
              const Text('Is haftay ke baqi points', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
              _box(fmt(asInt(info['pointsLeft']))),
              const SizedBox(height: 8),
              _GoldCard(children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    TextField(controller: _to, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'User ki SID likhein')),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, children: [for (final d in [7, 15, 30]) ChoiceChip(label: Text('$d din'), selected: _days == d, onSelected: (_) => setState(() => _days = d))]),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      for (final k in const [('svip', 'SVIP'), ('car', 'Car'), ('frame', 'Avatar frame')])
                        ChoiceChip(label: Text(k.$2), selected: _kind == k.$1, onSelected: (_) => setState(() => _kind = k.$1)),
                    ]),
                    if (_kind == 'svip') ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 6, children: [for (var l = 1; l <= 8; l++) ChoiceChip(label: Text('SVIP$l'), selected: _level == l, onSelected: (_) => setState(() => _level = l))]),
                    ],
                    const SizedBox(height: 14),
                    Row(children: [
                      const Expanded(child: Text('Points lagenge')),
                      Text(fmt(_cost), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFFFFD34D))),
                    ]),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final sid = int.tryParse(_to.text.trim());
                        if (sid == null) {
                          toast(context, 'SID likhein');
                          return;
                        }
                        setState(() => _busy = true);
                        try {
                          await context.read<Session>().api.post('/admin/welcome-gift', {'toSid': sid, 'days': _days, 'kind': _kind, if (_kind == 'svip') 'level': _level});
                          if (context.mounted) toast(context, 'Welcome gift bhej diya');
                          await _load();
                        } catch (e) {
                          if (context.mounted) toast(context, e.toString());
                        }
                        if (mounted) setState(() => _busy = false);
                      },
                child: const Text('Confirm'),
              ),
            ]),
    );
  }

  Widget _box(String text) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 6, bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(color: const Color(0xFF43307A), borderRadius: BorderRadius.circular(22)),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );
}
