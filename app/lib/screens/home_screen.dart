import '../widgets/tags.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import 'offers.dart';
import 'tasks_screen.dart';
import 'shell.dart';
import '../widgets/art.dart';
import '../widgets/room_extras.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _tabs = [('mine', 'My'), ('popular', 'Popular'), ('top', 'Top'), ('new', 'New')];
  static const _countries = [(null, 'Hot'), ('PK', 'Pakistan'), ('SA', 'Saudi Arabia'), ('AE', 'UAE'), ('US', 'USA'), ('IN', 'India'), ('AF', 'Afghanistan')];
  static const _boards = [('charm', 'Charm', Color(0xFF3B1E7A)), ('wealth', 'Wealth', Color(0xFF6B3F0C)), ('room', 'Rooms', Color(0xFF123A5A))];

  String _tab = 'popular';
  String? _country;
  List<RoomCard> _rooms = [];
  Map<int, int> _topCoins = {};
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
      if (_tab == 'top') {
        // rooms that got the most gifts today, with their score
        final res = await api.get('/rooms/top', {'period': 'day'});
        final list = (res['rooms'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _rooms = list.map((e) => RoomCard.fromJson(Map<String, dynamic>.from(e['room'] as Map))).toList();
        _topCoins = {for (final e in list) asInt((e['room'] as Map)['rid']): asInt(e['coins'])};
      } else {
        final res = await api.get('/rooms', {'tab': _tab, if (_country != null) 'country': _country});
        _rooms = (res['rooms'] as List).map((e) => RoomCard.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        _topCoins = {};
      }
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
          title: const Text('Create your room'),
          content: TextField(controller: t, maxLength: 40, decoration: const InputDecoration(hintText: 'Room name')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Create')),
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
        backgroundColor: AppColors.zari,
        foregroundColor: const Color(0xFF2A1A00),
        icon: const Icon(Icons.mic),
        label: Text(context.watch<Session>().myRoom == null ? 'Create room' : 'My room'),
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
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: display(_tab == t.$1 ? 26 : 19, color: _tab == t.$1 ? AppColors.ivory : AppColors.muted),
                        child: Text(t.$2),
                      ),
                    ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Daily rewards',
                    icon: const Icon(Icons.redeem, size: 26, color: AppColors.zari),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TasksScreen())),
                  ),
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
                      child: Text(board.$2, style: display(16, color: const Color(0xFF3A2400))),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 500),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
                        ),
                        child: Row(
                          key: ValueKey('${board.$1}-${_top.length}'),
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _podium(1, const Color(0xFFD9E2EC), 56),
                            _podium(0, AppColors.gold, 72),
                            _podium(2, const Color(0xFFE8A87C), 56),
                          ],
                        ),
                      ),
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
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.82),
                itemCount: 4,
                itemBuilder: (_, __) => const Shimmer(width: double.infinity, height: double.infinity),
              ),
            )
          else if (_rooms.isEmpty)
            SliverFillRemaining(child: Center(child: Text('No rooms are live yet.\nCreate your room and start the first party.', textAlign: TextAlign.center, style: display(18, color: AppColors.muted, weight: FontWeight.w600))))
          else ...[
            _roomGrid(0, _rooms.length < 4 ? _rooms.length : 4, bottom: 12),
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.only(bottom: 14), child: OfferSlider())),
            if (_rooms.length > 4) _roomGrid(4, _rooms.length),
            const SliverToBoxAdapter(child: SizedBox(height: 90)),
          ],
        ]),
      ),
    );
  }

  Widget _roomGrid(int from, int to, {double bottom = 0}) => SliverPadding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, bottom),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.82),
          itemCount: to - from,
          itemBuilder: (_, j) {
            final i = from + j;
            return TweenAnimationBuilder<double>(
              key: ValueKey('${_tab}-${_country}-${_rooms[i].rid}'),
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 350 + 60 * (i % 8)),
              curve: Curves.easeOutCubic,
              builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: child)),
              child: _RoomTile(room: _rooms[i], rank: _tab == 'top' ? i + 1 : null, coins: _topCoins[_rooms[i].rid]),
            );
          },
        ),
      );

  Widget _podium(int i, Color ring, double size) {
    final item = i < _top.length ? _top[i] : null;
    final user = item?['user'] == null ? null : AppUser.fromJson(Map<String, dynamic>.from(item!['user'] as Map));
    final label = user?.name ?? (item?['title'] as String?) ?? '-';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      user != null
          ? FramedAvatar(user: user, size: size)
          : Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white12, border: Border.all(color: ring, width: 3)), alignment: Alignment.center, child: Text(label.isEmpty ? '-' : label.substring(0, 1))),
      const SizedBox(height: 4),
      Pill('${i + 1}', color: ring, fg: const Color(0xFF1A1A2E)),
      SizedBox(width: 80, child: Text(label, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11))),
    ]);
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room, this.rank, this.coins});
  final RoomCard room;
  final int? rank;
  final int? coins;
  @override
  Widget build(BuildContext context) {
    final color = avatarColors[room.rid % avatarColors.length];
    return Pressable(
      onTap: () => openRoom(context, room.rid, locked: room.locked),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: room.level >= 10 ? AppColors.zari.withAlpha(160) : const Color(0xFF3A2F70), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          room.cover != null
              ? Image.network(absUrl(room.cover!), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
              : Container(
                  decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color, color.withAlpha(90)])),
                  alignment: const Alignment(0, -0.25),
                  child: Text(room.title.isEmpty ? '?' : room.title.substring(0, 1).toUpperCase(), style: display(56, color: const Color(0xFF150F2E))),
                ),
          // darken the bottom so the text stays readable on any cover
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0.45, 1], colors: [Colors.transparent, Color(0xE6150F2E)]),
            ),
          ),
          Positioned(
            left: 8,
            top: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                LiveBars(height: 11, color: room.online > 0 ? AppColors.firozi : AppColors.muted),
                const SizedBox(width: 5),
                Text('${room.online}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
          if (room.locked) const Positioned(right: 10, top: 10, child: Icon(Icons.lock_rounded, size: 18)),
          if (rank != null)
            Positioned(
              right: 8,
              top: room.locked ? 34 : 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: rank! <= 3 ? const [Color(0xFFFFD86B), Color(0xFFE08A00)] : const [Color(0xFF6D3FD8), Color(0xFF3B1E7A)]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('#$rank${coins == null ? '' : '  ${shortNum(coins!)}'}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: rank! <= 3 ? const Color(0xFF3A2400) : Colors.white)),
              ),
            ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(room.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: display(17)),
              const SizedBox(height: 4),
              Row(children: [
                RoomLevelBadge(level: room.level, height: 17),
                const SizedBox(width: 6),
                Pill(room.country, color: const Color(0xFF1F7A3F), fontSize: 10),
                const SizedBox(width: 6),
                Expanded(child: Text(room.owner.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _RoomSearch extends SearchDelegate<void> {
  _RoomSearch(this.session) : super(searchFieldLabel: 'Name or SID');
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
        if (users.isEmpty) return const Center(child: Text('Nothing found'));
        return ListView(children: [
          for (final u in users)
            ListTile(leading: FramedAvatar(user: u, size: 44), title: Text(u.name, style: TextStyle(color: nameColor(u), fontWeight: FontWeight.w700)), subtitle: TagsAndId(user: u)),
        ]);
      },
    );
  }
}
