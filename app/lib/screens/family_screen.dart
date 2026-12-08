import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';

const _crest = [
  [Color(0xFFF2B544), Color(0xFFE5487D)],
  [Color(0xFF27C2B0), Color(0xFF3B5BDB)],
  [Color(0xFF9B6BFF), Color(0xFFE5487D)],
  [Color(0xFFFF9D5C), Color(0xFFB91C1C)],
  [Color(0xFF8FE39B), Color(0xFF1E9E8F)],
];

List<Color> crestColors(int fid) => _crest[fid % _crest.length];

/// Round crest with the family badge text.
class FamilyCrest extends StatelessWidget {
  const FamilyCrest({super.key, required this.fid, required this.badge, this.size = 56});
  final int fid;
  final String badge;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = crestColors(fid);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(size * 0.45),
          topRight: Radius.circular(size * 0.45),
          bottomLeft: Radius.circular(size * 0.2),
          bottomRight: Radius.circular(size * 0.45),
        ),
        boxShadow: [BoxShadow(color: c[0].withAlpha(90), blurRadius: size * 0.3)],
      ),
      child: Text(badge, maxLines: 1, style: display(size * 0.28, color: Colors.white)),
    );
  }
}

/// Entry point: shows my family, or the ranking with a create button.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  Map<String, dynamic>? mine;
  List<Map<String, dynamic>> list = [];
  int createCost = 50000;
  bool loaded = false;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    try {
      final r = await Future.wait([api.get('/families/mine'), api.get('/families', {'q': _search.text.trim()})]);
      if (!mounted) return;
      setState(() {
        mine = r[0]['family'] == null ? null : Map<String, dynamic>.from(r[0]['family'] as Map);
        list = (r[1]['families'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        createCost = asInt(r[1]['createCost']);
        loaded = true;
      });
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  void _open(int fid) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => FamilyDetailScreen(fid: fid)));
    _load();
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final badge = TextEditingController();
    final slogan = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 24),
        child: StatefulBuilder(
          builder: (c, setS) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Family banayein', style: display(22)),
            const SizedBox(height: 14),
            Center(child: FamilyCrest(fid: name.text.length, badge: badge.text.isEmpty ? '?' : badge.text, size: 72)),
            const SizedBox(height: 14),
            TextField(controller: name, maxLength: 24, decoration: const InputDecoration(hintText: 'Family ka naam'), onChanged: (_) => setS(() {})),
            TextField(controller: badge, maxLength: 6, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(hintText: 'Badge (jaise SHN)'), onChanged: (_) => setS(() {})),
            TextField(controller: slogan, maxLength: 80, decoration: const InputDecoration(hintText: 'Nara (zaroori nahi)')),
            const SizedBox(height: 8),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('Banayein · ${fmt(createCost)} gold')),
          ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final r = await context.read<Session>().api.post('/families', {'name': name.text.trim(), 'badge': badge.text.trim(), 'slogan': slogan.text.trim()});
      if (!mounted) return;
      await context.read<Session>().refresh();
      toast(context, 'Family ban gayi!');
      _open(asInt(r['fid']));
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final my = mine;
    return Scaffold(
      appBar: AppBar(title: const Text('Family')),
      body: !loaded
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.zari,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                if (my != null)
                  Pressable(
                    onTap: () => _open(asInt(my['fid'])),
                    scale: 0.97,
                    child: _FamilyHero(f: my, label: 'Meri family'),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: const LinearGradient(colors: [Color(0xFF3B2A7A), Color(0xFF3A1A3F)])),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Apni family banayein', style: display(22)),
                      const SizedBox(height: 4),
                      const Text('Doston ko jama karein, naam ke sath family badge lagayein aur hafte ki ranking mein upar aayein.', style: TextStyle(color: AppColors.muted)),
                      const SizedBox(height: 12),
                      FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add), label: Text('Family banayein · ${fmt(createCost)} gold')),
                    ]),
                  ),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: Text('Is hafte ki ranking', style: display(20))),
                ]),
                const SizedBox(height: 8),
                TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                  decoration: const InputDecoration(hintText: 'Family ka naam ya ID', prefixIcon: Icon(Icons.search)),
                ),
                const SizedBox(height: 10),
                if (list.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('Koi family nahi mili', style: TextStyle(color: AppColors.muted)))),
                for (var i = 0; i < list.length; i++) _rankRow(i, list[i]),
              ]),
            ),
    );
  }

  Widget _rankRow(int i, Map<String, dynamic> f) {
    final medal = i < 3 ? const [Color(0xFFF2B544), Color(0xFFC0C7D6), Color(0xFFCD7F4E)][i] : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: medal == null ? null : Border.all(color: medal.withAlpha(140))),
      child: ListTile(
        onTap: () => _open(asInt(f['fid'])),
        leading: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 26, child: Text('${i + 1}', textAlign: TextAlign.center, style: display(18, color: medal ?? AppColors.muted))),
          const SizedBox(width: 6),
          FamilyCrest(fid: asInt(f['fid']), badge: '${f['badge']}', size: 40),
        ]),
        title: Text('${f['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text('${f['members']}/${f['maxMembers']} members · ID ${f['fid']}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(fmt(asInt(f['weekGold'])), style: display(16, color: AppColors.zari)),
          const Text('gold', style: TextStyle(fontSize: 11, color: AppColors.muted)),
        ]),
      ),
    );
  }
}

class _FamilyHero extends StatelessWidget {
  const _FamilyHero({required this.f, this.label});
  final Map<String, dynamic> f;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final c = crestColors(asInt(f['fid']));
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c[0].withAlpha(150), AppColors.surface, c[1].withAlpha(110)]),
        border: Border.all(color: c[0].withAlpha(160)),
      ),
      child: Row(children: [
        FamilyCrest(fid: asInt(f['fid']), badge: '${f['badge']}', size: 72),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (label != null) Text(label!, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            Text('${f['name']}', style: display(24)),
            if ('${f['slogan'] ?? ''}'.isNotEmpty) Text('${f['slogan']}', style: const TextStyle(color: AppColors.ivory, fontStyle: FontStyle.italic)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              Pill('${f['members']}/${f['maxMembers']} members', color: Colors.black26),
              Pill('Hafta: ${fmt(asInt(f['weekGold']))} gold', color: Colors.black26, fg: AppColors.zari),
              Pill('ID ${f['fid']}', color: Colors.black26),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class FamilyDetailScreen extends StatefulWidget {
  const FamilyDetailScreen({super.key, required this.fid});
  final int fid;
  @override
  State<FamilyDetailScreen> createState() => _FamilyDetailScreenState();
}

class _FamilyDetailScreenState extends State<FamilyDetailScreen> {
  Map<String, dynamic>? data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.get('/families/${widget.fid}');
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> _act(Future<Map<String, dynamic>> Function() call, String ok) async {
    try {
      await call();
      if (!mounted) return;
      await context.read<Session>().refresh();
      toast(context, ok);
      await _load();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final me = context.watch<Session>().me!;
    final api = context.read<Session>().api;
    final inThis = d?['mine'] == true;
    final myRole = inThis ? me.familyRole : null;
    return Scaffold(
      appBar: AppBar(title: Text(d == null ? 'Family' : '${(d['family'] as Map)['name']}')),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.zari,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                _FamilyHero(f: Map<String, dynamic>.from(d['family'] as Map)),
                const SizedBox(height: 12),
                if (!inThis && me.familyBadge == null)
                  FilledButton.icon(
                    onPressed: () => _act(() => api.post('/families/${widget.fid}/join'), 'Family mein shamil ho gaye!'),
                    icon: const Icon(Icons.group_add),
                    label: const Text('Shamil hon'),
                  ),
                if (inThis)
                  Row(children: [
                    if (myRole == 'leader')
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final t = TextEditingController(text: '${(d['family'] as Map)['slogan'] ?? ''}');
                            final v = await showDialog<String>(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: const Text('Family ka nara'),
                                content: TextField(controller: t, maxLength: 80),
                                actions: [FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Save'))],
                              ),
                            );
                            if (v != null) _act(() => api.patch('/families/mine', {'slogan': v}), 'Nara badal gaya');
                          },
                          icon: const Icon(Icons.edit),
                          label: const Text('Nara badlein'),
                        ),
                      ),
                    if (myRole == 'leader') const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.mehndi),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Family chhorein?'),
                              content: Text(myRole == 'leader' ? 'Aap leader hain. Leadership agle elder ya member ko mil jayegi. Akele hain to family band ho jayegi.' : 'Aap ka family badge hat jayega.'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Nahi')),
                                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Chhorein')),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await _act(() => api.post('/families/leave'), 'Family chhor di');
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        },
                        icon: const Icon(Icons.logout),
                        label: const Text('Chhorein'),
                      ),
                    ),
                  ]),
                const SizedBox(height: 18),
                Text('Members', style: display(20)),
                const SizedBox(height: 8),
                for (final m in (d['members'] as List).map((e) => Map<String, dynamic>.from(e as Map))) _member(m, myRole),
              ]),
            ),
    );
  }

  Widget _member(Map<String, dynamic> m, String? myRole) {
    final u = AppUser.fromJson(m);
    final role = u.familyRole ?? 'member';
    final canManage = (myRole == 'leader' && role != 'leader') || (myRole == 'elder' && role == 'member');
    final roleName = {'leader': 'Leader', 'elder': 'Elder', 'member': 'Member'}[role]!;
    final api = context.read<Session>().api;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: FramedAvatar(user: u, size: 42),
        title: Text(u.name, style: TextStyle(fontWeight: FontWeight.w800, color: nameColor(u))),
        subtitle: Row(children: [
          Pill(roleName, color: role == 'leader' ? AppColors.zari : role == 'elder' ? const Color(0xFF6D3FE0) : AppColors.raised, fg: role == 'leader' ? const Color(0xFF2A1A00) : Colors.white),
          const SizedBox(width: 6),
          Text('${fmt(asInt(m['weekGold']))} gold is hafte', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
        trailing: canManage
            ? PopupMenuButton<String>(
                onSelected: (a) => _act(() => api.post('/families/members/${u.sid}', {'action': a}), a == 'kick' ? 'Nikal diya' : 'Rutba badal gaya'),
                itemBuilder: (_) => [
                  if (myRole == 'leader' && role == 'member') const PopupMenuItem(value: 'elder', child: Text('Elder banayein')),
                  if (myRole == 'leader' && role == 'elder') const PopupMenuItem(value: 'member', child: Text('Member banayein')),
                  const PopupMenuItem(value: 'kick', child: Text('Family se nikalein')),
                ],
              )
            : null,
      ),
    );
  }
}
