import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/room_controller.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/art.dart';

class RoomSettingsScreen extends StatelessWidget {
  const RoomSettingsScreen({super.key});

  Future<void> _patch(BuildContext context, Map<String, dynamic> body) async {
    final c = context.read<RoomController>();
    try {
      await context.read<Session>().api.patch('/rooms/${c.rid}', body);
      await c.refreshInfo();
      if (context.mounted) toast(context, 'Save ho gaya');
    } catch (e) {
      if (context.mounted) toast(context, e.toString());
    }
  }

  Future<String?> _ask(BuildContext context, String title, String initial, {int maxLines = 1, bool secret = false}) {
    final t = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(controller: t, maxLines: maxLines, obscureText: secret),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Save')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<RoomController>();
    final r = c.room;
    final locked = r['locked'] == true;
    return Scaffold(
      backgroundColor: const Color(0xFF100C24),
      appBar: AppBar(title: const Text('Room Settings', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(children: [
        ListTile(
          title: const Text('Room title'),
          trailing: Text((r['title'] ?? '') as String, style: const TextStyle(fontWeight: FontWeight.w700)),
          onTap: () async {
            final v = await _ask(context, 'Room title', (r['title'] ?? '') as String);
            if (v != null && v.isNotEmpty && context.mounted) await _patch(context, {'title': v});
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Room ka background', style: display(16)),
        ),
        SizedBox(
          height: 150,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final t in roomThemes)
              GestureDetector(
                onTap: () => _patch(context, {'theme': t.$1}),
                child: Container(
                  width: 84,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: roomBackground(r['theme'] as String?) == roomBackground(t.$1) ? AppColors.zari : Colors.white12, width: 2),
                    image: DecorationImage(image: AssetImage(roomBackground(t.$1)), fit: BoxFit.cover),
                  ),
                  alignment: Alignment.bottomCenter,
                  padding: const EdgeInsets.all(6),
                  child: Text(t.$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 6)])),
                ),
              ),
          ]),
        ),
        ListTile(
          title: const Text('Announcement'),
          subtitle: Text((r['announcement'] ?? '') as String, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () async {
            final v = await _ask(context, 'Announcement', (r['announcement'] ?? '') as String, maxLines: 5);
            if (v != null && context.mounted) await _patch(context, {'announcement': v});
          },
        ),
        ListTile(
          title: const Text('Country'),
          trailing: Text((r['country'] ?? '') as String),
          onTap: () async {
            final v = await showDialog<String>(
              context: context,
              builder: (d) => SimpleDialog(title: const Text('Country'), children: [
                for (final x in const [('PK', 'Pakistan'), ('SA', 'Saudi Arabia'), ('AE', 'UAE'), ('US', 'USA'), ('IN', 'India'), ('AF', 'Afghanistan'), ('GB', 'UK')])
                  SimpleDialogOption(onPressed: () => Navigator.pop(d, x.$1), child: Text(x.$2)),
              ]),
            );
            if (v != null && context.mounted) await _patch(context, {'country': v});
          },
        ),
        ListTile(
          title: const Text('Room lock'),
          trailing: Icon(locked ? Icons.lock : Icons.lock_open, color: locked ? AppColors.gold : AppColors.muted),
          onTap: () async {
            if (locked) {
              await _patch(context, {'password': null});
            } else {
              final v = await _ask(context, 'Password (4-20)', '', secret: true);
              if (v != null && v.length >= 4 && context.mounted) await _patch(context, {'password': v});
            }
          },
        ),
        ListTile(
          title: const Text('Room admins'),
          trailing: Text('${c.stats['admins'] ?? 0}/${c.stats['maxAdmins'] ?? 100}', style: const TextStyle(color: Color(0xFFD946EF), fontWeight: FontWeight.w700)),
          onTap: c.isOwner ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _MemberList(kind: 'admins'))) : null,
        ),
        ListTile(
          title: const Text('Block list'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _MemberList(kind: 'blocks'))),
        ),
        SwitchListTile(title: const Text('Chat mein emojis'), value: r['emojisOn'] == true, onChanged: (v) => _patch(context, {'emojisOn': v})),
        SwitchListTile(title: const Text('Chat mein dice'), value: r['diceOn'] == true, onChanged: (v) => _patch(context, {'diceOn': v})),
      ]),
    );
  }
}

class _MemberList extends StatefulWidget {
  const _MemberList({required this.kind});
  final String kind; // admins | blocks
  @override
  State<_MemberList> createState() => _MemberListState();
}

class _MemberListState extends State<_MemberList> {
  List<AppUser> _users = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _base => '/rooms/${context.read<RoomController>().rid}/${widget.kind}';

  Future<void> _load() async {
    try {
      final res = await context.read<Session>().api.get(_base);
      final list = (res[widget.kind == 'admins' ? 'admins' : 'blocked'] as List);
      setState(() => _users = list.map((e) => AppUser.fromJson(Map<String, dynamic>.from(e as Map))).toList());
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return Scaffold(
      appBar: AppBar(title: Text(widget.kind == 'admins' ? 'Room admins' : 'Block list')),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final t = TextEditingController();
          final sid = await showDialog<String>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('User ki SID'),
              content: TextField(controller: t, keyboardType: TextInputType.number),
              actions: [FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Add'))],
            ),
          );
          if (sid == null || int.tryParse(sid) == null) return;
          try {
            await api.post(_base, {'sid': int.parse(sid)});
            await _load();
          } catch (e) {
            if (context.mounted) toast(context, e.toString());
          }
        },
        child: const Icon(Icons.add),
      ),
      body: ListView(children: [
        for (final u in _users)
          ListTile(
            leading: Avatar(user: u),
            title: Text(u.name),
            subtitle: Text('SID ${u.sid}'),
            trailing: IconButton(
              tooltip: 'Hatayein',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () async {
                await api.delete('$_base/${u.sid}');
                await _load();
              },
            ),
          ),
      ]),
    );
  }
}
