import '../widgets/tags.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

/// Explore: daily / weekly leaderboards.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String _type = 'wealth';
  String _period = 'day';
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<Session>().api.get('/rankings', {'type': _type, 'period': _period});
      _items = (res['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(centerTitle: false, backgroundColor: AppColors.bg, title: const Text('Explore', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'wealth', label: Text('Wealth')),
              ButtonSegment(value: 'charm', label: Text('Charm')),
              ButtonSegment(value: 'room', label: Text('Rooms')),
            ],
            selected: {_type},
            onSelectionChanged: (v) {
              _type = v.first;
              _load();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            ChoiceChip(label: const Text('Today'), selected: _period == 'day', onSelected: (_) { _period = 'day'; _load(); }),
            const SizedBox(width: 8),
            ChoiceChip(label: const Text('This week'), selected: _period == 'week', onSelected: (_) { _period = 'week'; _load(); }),
          ]),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? const Center(child: Text('No rankings yet', style: TextStyle(color: AppColors.muted)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        itemCount: _items.length,
                        itemBuilder: (_, i) {
                          final it = _items[i];
                          final rank = asInt(it['rank']);
                          final rankColor = rank == 1 ? AppColors.gold : rank == 2 ? const Color(0xFFD9E2EC) : rank == 3 ? const Color(0xFFE8A87C) : AppColors.muted;
                          if (it['user'] == null) {
                            return ListTile(
                              leading: Text('$rank', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: rankColor)),
                              title: Text((it['title'] ?? '') as String),
                              subtitle: Text('Room ID ${it['rid']}'),
                              trailing: Text(fmt(asInt(it['score'])), style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
                              onTap: () => openRoom(context, asInt(it['rid'])),
                            );
                          }
                          final u = AppUser.fromJson(Map<String, dynamic>.from(it['user'] as Map));
                          return ListTile(
                            leading: SizedBox(
                              width: 80,
                              child: Row(children: [
                                SizedBox(width: 26, child: Text('$rank', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: rankColor))),
                                FramedAvatar(user: u, size: 44),
                              ]),
                            ),
                            title: Text(u.name, style: TextStyle(color: nameColor(u), fontWeight: FontWeight.w700)),
                            subtitle: UserTags(user: u, compact: true),
                            trailing: Text(fmt(asInt(it['score'])), style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
                          );
                        },
                      ),
                    ),
        ),
      ]),
    );
  }
}
