import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  List<Map<String, dynamic>> _convs = [];
  bool _loading = true;
  void Function()? _unsub;

  @override
  void initState() {
    super.initState();
    _load();
    _unsub = context.read<Session>().rt.on('dm', (_) => _load());
  }

  @override
  void dispose() {
    _unsub?.call();
    super.dispose();
  }

  Future<void> _load() async {
    final s = context.read<Session>();
    try {
      final res = await s.api.get('/messages');
      _convs = (res['conversations'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      s.setUnread(asInt(res['unreadTotal']));
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  String _time(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final now = DateTime.now();
    if (now.difference(d).inHours < 24 && now.day == d.day) return DateFormat('HH:mm').format(d);
    if (now.difference(d).inDays < 7) return DateFormat('EEEE').format(d);
    return DateFormat('dd/MM').format(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        backgroundColor: AppColors.bg,
        title: const Text('Messages', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Sab parha hua karein',
            icon: const Icon(Icons.cleaning_services_outlined),
            onPressed: () async {
              await context.read<Session>().api.post('/messages/read-all');
              await _load();
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _convs.isEmpty
                  ? ListView(children: const [SizedBox(height: 200), Center(child: Text('Abhi koi message nahi', style: TextStyle(color: AppColors.muted)))])
                  : ListView.builder(
                      itemCount: _convs.length,
                      itemBuilder: (_, i) {
                        final c = _convs[i];
                        final peer = AppUser.fromJson(Map<String, dynamic>.from(c['peer'] as Map));
                        final last = Map<String, dynamic>.from(c['last'] as Map);
                        final highlight = c['system'] == true || c['pinned'] == true;
                        final unread = asInt(c['unread']);
                        return Container(
                          margin: highlight ? const EdgeInsets.symmetric(horizontal: 6, vertical: 3) : EdgeInsets.zero,
                          decoration: highlight ? BoxDecoration(color: c['system'] == true ? const Color(0xFF3B1F7A) : const Color(0xFF241A52), borderRadius: BorderRadius.circular(40)) : null,
                          child: ListTile(
                            leading: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: Avatar(user: peer, size: 50)),
                            title: Text(peer.name, style: TextStyle(fontWeight: FontWeight.w800, color: c['system'] == true ? const Color(0xFFC4A1FF) : nameColor(peer))),
                            subtitle: Text((last['body'] ?? '') as String, maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Text(_time(asInt(last['at'])), style: const TextStyle(fontSize: 12, color: Color(0xFF8E86B0))),
                              if (c['pinned'] == true) const Icon(Icons.push_pin, size: 16, color: Color(0xFF8E86B0)),
                            ]),
                            onTap: () async {
                              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(peer: peer)));
                              _load();
                            },
                            onLongPress: () async {
                              final api = context.read<Session>().api;
                              if (c['pinned'] == true) {
                                await api.delete('/messages/${peer.sid}/pin');
                              } else {
                                await api.post('/messages/${peer.sid}/pin');
                              }
                              _load();
                            },
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.peer});
  final AppUser peer;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  List<Map<String, dynamic>> _msgs = [];
  void Function()? _unsub;

  @override
  void initState() {
    super.initState();
    _load();
    _unsub = context.read<Session>().rt.on('dm', (d) {
      final m = Map<String, dynamic>.from(d as Map);
      final from = AppUser.fromJson(Map<String, dynamic>.from(m['from'] as Map));
      if (from.id == widget.peer.id && mounted) {
        setState(() => _msgs.add(Map<String, dynamic>.from(m['message'] as Map)));
      }
    });
  }

  @override
  void dispose() {
    _unsub?.call();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final res = await context.read<Session>().api.get('/messages/${widget.peer.sid}');
    if (mounted) setState(() => _msgs = (res['messages'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList());
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    try {
      final res = await context.read<Session>().api.post('/messages/${widget.peer.sid}', {'body': t});
      setState(() => _msgs.add(Map<String, dynamic>.from(res['message'] as Map)));
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.peer.name)),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            reverse: true,
            padding: const EdgeInsets.all(12),
            itemCount: _msgs.length,
            itemBuilder: (_, i) {
              final m = _msgs[_msgs.length - 1 - i];
              final mine = m['mine'] == true;
              final system = m['type'] == 'system';
              return Align(
                alignment: system ? Alignment.center : (mine ? Alignment.centerRight : Alignment.centerLeft),
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  constraints: const BoxConstraints(maxWidth: 280),
                  decoration: BoxDecoration(
                    color: system ? const Color(0xFF3B1F7A) : (mine ? AppColors.violet : AppColors.surface),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text((m['body'] ?? '') as String),
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: TextField(controller: _text, onSubmitted: (_) => _send(), decoration: const InputDecoration(hintText: 'Message likhein', isDense: true))),
              IconButton(tooltip: 'Send', onPressed: _send, icon: const Icon(Icons.send, color: AppColors.purple)),
            ]),
          ),
        ),
      ]),
    );
  }
}
