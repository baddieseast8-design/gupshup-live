import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _tabs = [('mine', 'My'), ('popular', 'Popular'), ('new', 'New')];
  static const _countries = [(null, 'Hot'), ('PK', 'Pakistan'), ('SA', 'Saudi Arabia'), ('AE', 'UAE'), ('US', 'USA'), ('IN', 'India'), ('AF', 'Afghanistan')];
  static const _boards = [('charm', 'Charm', Color(0xFF4B2A9E)), ('wealth', 'Wealth', Color(0xFF8A5A12)), ('room', 'Rooms', Color(0xFF1E3A8A))];

  String _tab = 'popular';
  String? _country;
  List<RoomCard> _rooms = [];
  bool _loading = true;
  int _board = 0;
  List<Map<String, dynamic>> _top = [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _loadBoard();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      _board = (_board + 1) % _boards.length;
      _loadBoard();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    setState(() => _loading = true);
    try {
      final res = await api.get('/rooms', {'tab': _tab, if (_country != null) 'country': _country});
      _rooms = (res['rooms'] as List).map((e) => RoomCard.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadBoard() async {
    try {
      final res = await context.read<Session>().api.get('/rankings', {'type': _boards[_board].$1, 'period': 'day'});
      _top = (res['items'] as List).take(3).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _myRoom() async {
    final s = context.read<Session>();
    if (s.myRoom != null) {
      await openRoom(context, asInt(s.myRoom!['rid']));
      return;
    }
    final title = await showDialog<String>(
      context: context,
      builder: (c) {
        final t = TextEditingController();
        return AlertDialog(
          title: const Text('Apna room banayein'),
          content: TextField(controller: t, maxLength: 40, decoration: const InputDecoration(hintText: 'Room ka naam')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Banayein')),
          ],
        );
      },
    );
    if (title == null || title.isEmpty) return;
    try {
      final res = await s.api.post('/rooms', {'title': title});
      await s.refresh();
      if (mounted) await openRoom(context, asInt((res['room'] as Map)['rid']));
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final board = _boards[_board];
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _myRoom,
        backgroundColor: AppColors.coral,
        foregroundColor: const Color(0xFF1A0702),
        icon: const Icon(Icons.mic),
        label: Text(context.watch<Session>().myRoom == null ? 'Room banayein' : 'Mera room'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _load();
          await _loadBoard();
        },
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              color: board.$3,
              padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 10, 8, 14),
              child: Column(children: [
                Row(children: [
                  for (final t in _tabs)
                    TextButton(
                      onPressed: () {
                        setState(() => _tab = t.$1);
                        _load();
                      },
                      child: Text(t.$2, style: TextStyle(fontSize: _tab == t.$1 ? 22 : 17, fontWeight: FontWeight.w800, color: _tab == t.$1 ? Colors.white : AppColors.muted)),
                    ),
                  const Spacer(),
                  IconButton(tooltip: 'Search', icon: const Icon(Icons.search, size: 28), onPressed: () => showSearch(context: context, delegate: _RoomSearch(context.read<Session>()))),
                ]),
                SizedBox(
                  height: 120,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Container(
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFFFE7A3), width: 3)),
                      child: Text(board.$2, style: const TextStyle(color: Color(0xFF3A2400), fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        _podium(1, const Color(0xFFD9E2EC), 56),
                        _podium(0, AppColors.gold, 72),
                        _podium(2, const Color(0xFFE8A87C), 56),
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                children: [
                  for (final c in _countries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.$2),
                        selected: _country == c.$1,
                        onSelected: (_) {
                          setState(() => _country = c.$1);
                          _load();
                        },
                        selectedColor: const Color(0xFF3B1F7A),
                        shape: StadiumBorder(side: BorderSide(color: _country == c.$1 ? AppColors.purple : const Color(0xFF3A2F66))),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
          else if (_rooms.isEmpty)
            const SliverFillRemaining(child: Center(child: Text('Abhi koi room nahi. Apna room banayein!', style: TextStyle(color: AppColors.muted))))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.82),
                itemCount: _rooms.length,
                itemBuilder: (_, i) => _RoomTile(room: _rooms[i]),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _podium(int i, Color ring, double size) {
    final item = i < _top.length ? _top[i] : null;
    final user = item?['user'] == null ? null : AppUser.fromJson(Map<String, dynamic>.from(item!['user'] as Map));
    final label = user?.name ?? (item?['title'] as String?) ?? '-';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      user != null
          ? Avatar(user: user, size: size, ring: ring)
          : Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white12, border: Border.all(color: ring, width: 3)), alignment: Alignment.center, child: Text(label.isEmpty ? '-' : label.substring(0, 1))),
      const SizedBox(height: 4),
      Pill('${i + 1}', color: ring, fg: const Color(0xFF1A1A2E)),
      SizedBox(width: 80, child: Text(label, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11))),
    ]);
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room});
  final RoomCard room;
  @override
  Widget build(BuildContext context) {
    final color = avatarColors[room.rid % avatarColors.length];
    return InkWell(
      onTap: () => openRoom(context, room.rid, locked: room.locked),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF6D4BD8), width: 2)),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              room.cover != null
                  ? Image.network(room.cover!, fit: BoxFit.cover)
                  : Container(color: color, alignment: Alignment.center, child: Text(room.title.isEmpty ? '?' : room.title.substring(0, 1).toUpperCase(), style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w800, color: Color(0xFF0F0B1E)))),
              Positioned(left: 8, top: 8, child: Pill('▮ ${room.online}', color: Colors.black54, fontSize: 12)),
              if (room.locked) const Positioned(right: 8, top: 8, child: Icon(Icons.lock, size: 18)),
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Row(children: [
                  Pill('Lv ${room.level}', color: const Color(0xFF3B82F6)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(room.title, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 4)]))),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              Pill(room.country, color: const Color(0xFF1F7A3F), fontSize: 10),
              const SizedBox(width: 6),
              Expanded(child: Text(room.owner.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFFC9BFF0)))),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _RoomSearch extends SearchDelegate<void> {
  _RoomSearch(this.session) : super(searchFieldLabel: 'Naam ya SID');
  final Session session;

  @override
  List<Widget> buildActions(BuildContext context) => [IconButton(onPressed: () => query = '', icon: const Icon(Icons.clear))];
  @override
  Widget buildLeading(BuildContext context) => BackButton(onPressed: () => close(context, null));
  @override
  Widget buildSuggestions(BuildContext context) => const SizedBox();
  @override
  Widget buildResults(BuildContext context) {
    return FutureBuilder(
      future: session.api.get('/users/search', {'q': query}),
      builder: (c, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final users = (snap.data!['users'] as List).map((e) => AppUser.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        if (users.isEmpty) return const Center(child: Text('Kuch nahi mila'));
        return ListView(children: [
          for (final u in users)
            ListTile(leading: Avatar(user: u), title: Text(u.name, style: TextStyle(color: nameColor(u))), subtitle: Text('SID ${u.sid}')),
        ]);
      },
    );
  }
}
