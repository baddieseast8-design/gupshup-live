import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import '../widgets/tags.dart';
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
      if (context.mounted) toast(context, 'Saved');
    } catch (e) {
      if (context.mounted) toast(context, e.toString());
    }
  }

  /// Pick a cover photo, shrink it on the phone and upload it.
  Future<void> _cover(BuildContext context) async {
    final c = context.read<RoomController>();
    final api = context.read<Session>().api;
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 720, maxHeight: 720, imageQuality: 80);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > 1500 * 1024) throw 'The picture is too large, pick a smaller one';
      final mime = bytes.length > 12 && bytes[0] == 0x89 && bytes[1] == 0x50
          ? 'image/png'
          : bytes.length > 12 && bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50
              ? 'image/webp'
              : 'image/jpeg';
      await api.post('/rooms/${c.rid}/cover', {'image': 'data:$mime;base64,${base64Encode(bytes)}'});
      await c.refreshInfo();
      if (context.mounted) toast(context, 'Cover photo updated');
    } catch (e) {
      if (context.mounted) toast(context, '$e');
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
        ListTile(
          title: const Text('Cover photo'),
          subtitle: const Text('Shown on the room card and the room header'),
          trailing: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.zari)),
            clipBehavior: Clip.antiAlias,
            child: (r['cover'] as String?) == null
                ? const Icon(Icons.add_photo_alternate_outlined, color: AppColors.zari)
                : Image.network(absUrl(r['cover'] as String), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.image_not_supported_outlined)),
          ),
          onTap: () => _cover(context),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Seats on the mic', style: display(16)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 5, label: Text('5 seats'), icon: Icon(Icons.person_rounded)),
              ButtonSegment(value: 10, label: Text('10 seats'), icon: Icon(Icons.groups_2_rounded)),
              ButtonSegment(value: 15, label: Text('15 seats'), icon: Icon(Icons.groups_rounded)),
            ],
            selected: {c.seatCount},
            onSelectionChanged: (v) => _patch(context, {'seatCount': v.first}),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text('With fewer seats, people on the removed seats come off the mic.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ),
        SwitchListTile(
          title: const Text('Mic needs approval'),
          subtitle: const Text('People ask for the mic and an admin lets them in'),
          value: c.micApproval,
          onChanged: (v) => _patch(context, {'micMode': v ? 'approval' : 'free'}),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Room background', style: display(16)),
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
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_motionIcon(t.$3), size: 18, color: Colors.white),
                    Text(t.$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 6)])),
                  ]),
                ),
              ),
          ]),
        ),
        ListTile(
          title: const Text('Room notice'),
          subtitle: Text(((r['announcement'] ?? '') as String).isEmpty ? 'Scrolls at the top of the room' : (r['announcement'] as String), maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () async {
            final v = await _ask(context, 'Room notice', (r['announcement'] ?? '') as String, maxLines: 5);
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
          subtitle: Text(c.isOwner ? 'Supervisors can enter without the code' : 'Only the room owner can lock the room'),
          trailing: Icon(locked ? Icons.lock : Icons.lock_open, color: locked ? AppColors.gold : AppColors.muted),
          enabled: c.isOwner,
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
          leading: const ProBadge('room_super', height: 20),
          title: const Text('Supervisors'),
          subtitle: const Text('Added by the owner. They can add admins and enter a locked room.'),
          trailing: Text('${c.stats['supervisors'] ?? 0}/${c.stats['maxSupervisors'] ?? 5}', style: const TextStyle(color: Color(0xFFA78BFA), fontWeight: FontWeight.w700)),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _MemberList(kind: 'supervisors', canEdit: c.isOwner))),
        ),
        ListTile(
          leading: const ProBadge('room_admin', height: 20),
          title: const Text('Room admins'),
          subtitle: const Text('Added by the owner or a supervisor. They can kick, mute and clear the chat.'),
          trailing: Text('${c.stats['admins'] ?? 0}/${c.stats['maxAdmins'] ?? 200}', style: const TextStyle(color: Color(0xFF2DD4BF), fontWeight: FontWeight.w700)),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _MemberList(kind: 'admins', canEdit: c.isOwner || c.isSupervisor))),
        ),
        ListTile(
          title: const Text('Block list'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _MemberList(kind: 'blocks', canEdit: true))),
        ),
        SwitchListTile(title: const Text('Emojis in chat'), value: r['emojisOn'] == true, onChanged: (v) => _patch(context, {'emojisOn': v})),
        SwitchListTile(title: const Text('Dice in chat'), value: r['diceOn'] == true, onChanged: (v) => _patch(context, {'diceOn': v})),
      ]),
    );
  }
}

IconData _motionIcon(String m) => switch (m) {
      'rain' => Icons.water_drop_rounded,
      'snow' => Icons.ac_unit_rounded,
      'beams' => Icons.highlight_rounded,
      'meteors' => Icons.auto_awesome_rounded,
      'petals' => Icons.local_florist_rounded,
      'fireflies' => Icons.flare_rounded,
      'twinkle' => Icons.star_rounded,
      _ => Icons.blur_on_rounded,
    };

class _MemberList extends StatefulWidget {
  const _MemberList({required this.kind, this.canEdit = false});
  final String kind; // supervisors | admins | blocks
  final bool canEdit;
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
      final list = (res[widget.kind == 'blocks' ? 'blocked' : widget.kind] as List);
      setState(() => _users = list.map((e) => AppUser.fromJson(Map<String, dynamic>.from(e as Map))).toList());
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return Scaffold(
      appBar: AppBar(title: Text(switch (widget.kind) { 'supervisors' => 'Supervisors (max 5)', 'admins' => 'Room admins (max 200)', _ => 'Block list' })),
      floatingActionButton: !widget.canEdit ? null : FloatingActionButton(
        onPressed: () async {
          final t = TextEditingController();
          final sid = await showDialog<String>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('User SID'),
              content: TextField(controller: t, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'User ID')),
              actions: [FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Add'))],
            ),
          );
          if (sid == null || int.tryParse(sid) == null) return;
          try {
            await api.post(_base, {'sid': int.parse(sid)});
            await _load();
            if (context.mounted) await context.read<RoomController>().refreshInfo();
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
            subtitle: TagsAndId(user: u, roomRole: u.roomRole),
            trailing: !widget.canEdit
                ? null
                : IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () async {
                      try {
                        await api.delete('$_base/${u.sid}');
                        await _load();
                        if (context.mounted) await context.read<RoomController>().refreshInfo();
                      } catch (e) {
                        if (context.mounted) toast(context, '$e');
                      }
                    },
                  ),
          ),
      ]),
    );
  }
}
