import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';

String _ago(int ms) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return 'abhi';
  if (d.inHours < 1) return '${d.inMinutes} min';
  if (d.inDays < 1) return '${d.inHours} ghante';
  if (d.inDays < 7) return '${d.inDays} din';
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${t.day}/${t.month}/${t.year}';
}

/// Moments: a feed of short posts with an optional photo.
class MomentsScreen extends StatefulWidget {
  const MomentsScreen({super.key, this.sid, this.title});
  /// When set, shows only this user's moments.
  final int? sid;
  final String? title;
  @override
  State<MomentsScreen> createState() => _MomentsScreenState();
}

class _MomentsScreenState extends State<MomentsScreen> {
  String tab = 'all';
  final List<Map<String, dynamic>> items = [];
  bool loading = false;
  bool end = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _load();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (loading || (end && !reset)) return;
    setState(() => loading = true);
    try {
      final q = <String, dynamic>{'tab': tab};
      if (widget.sid != null) q['sid'] = widget.sid;
      if (!reset && items.isNotEmpty) q['before'] = items.last['id'];
      final d = await context.read<Session>().api.get('/moments', q);
      final list = (d['moments'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() {
        if (reset) items.clear();
        items.addAll(list);
        end = list.length < 20;
      });
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _compose() async {
    final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _Composer()));
    if (posted == true) _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final mine = widget.sid != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? 'Moments'),
        automaticallyImplyLeading: mine,
        bottom: mine
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(46),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(children: [
                    for (final t in const [('all', 'Sab'), ('following', 'Following')])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(t.$2),
                          selected: tab == t.$1,
                          onSelected: (_) {
                            setState(() {
                              tab = t.$1;
                              end = false;
                            });
                            _load(reset: true);
                          },
                        ),
                      ),
                  ]),
                ),
              ),
      ),
      floatingActionButton: mine
          ? null
          : FloatingActionButton.extended(
              heroTag: 'moment-fab',
              onPressed: _compose,
              backgroundColor: AppColors.zari,
              foregroundColor: const Color(0xFF2A1A00),
              icon: const Icon(Icons.edit),
              label: const Text('Post', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
      body: RefreshIndicator(
        color: AppColors.zari,
        onRefresh: () => _load(reset: true),
        child: items.isEmpty && !loading
            ? ListView(children: [
                const SizedBox(height: 140),
                const Icon(Icons.photo_camera_outlined, size: 54, color: AppColors.muted),
                const SizedBox(height: 10),
                Center(child: Text(tab == 'following' ? 'Jin ko follow karte hain un ke moments yahan aayenge' : 'Abhi koi moment nahi. Pehla aap post karein!', style: const TextStyle(color: AppColors.muted))),
              ])
            : ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                itemCount: items.length + (loading ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i >= items.length) return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
                  return _MomentCard(
                    key: ValueKey(items[i]['id']),
                    m: items[i],
                    onDeleted: () => setState(() => items.removeAt(i)),
                  );
                },
              ),
      ),
    );
  }
}

class _MomentCard extends StatefulWidget {
  const _MomentCard({super.key, required this.m, required this.onDeleted});
  final Map<String, dynamic> m;
  final VoidCallback onDeleted;
  @override
  State<_MomentCard> createState() => _MomentCardState();
}

class _MomentCardState extends State<_MomentCard> {
  late bool liked = widget.m['liked'] == true;
  late int likes = asInt(widget.m['likes']);
  late int comments = asInt(widget.m['comments']);
  int heartNonce = 0;

  Future<void> _like({bool fromDoubleTap = false}) async {
    if (fromDoubleTap && liked) {
      setState(() => heartNonce++);
      return;
    }
    final before = liked;
    setState(() {
      liked = !liked;
      likes += liked ? 1 : -1;
      if (liked) heartNonce++;
    });
    try {
      final r = await context.read<Session>().api.post('/moments/${widget.m['id']}/like');
      if (mounted) {
        setState(() {
          liked = r['liked'] == true;
          likes = asInt(r['likes']);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          liked = before;
          likes += before ? 1 : -1;
        });
        toast(context, '$e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final u = AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map));
    final me = context.read<Session>().me;
    final img = m['imageUrl'] as String?;
    final text = '${m['text'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 6),
          child: Row(children: [
            FramedAvatar(user: u, size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.name, style: TextStyle(fontWeight: FontWeight.w800, color: nameColor(u))),
                const SizedBox(height: 2),
                Row(children: [
                  if (u.svipLevel > 0) ...[Pill('SVIP${u.svipLevel}', color: const Color(0xFFB91C1C), fg: const Color(0xFFFFE58A)), const SizedBox(width: 4)],
                  if (u.familyBadge != null) ...[FamilyBadge(badge: u.familyBadge!, leader: u.familyRole == 'leader'), const SizedBox(width: 4)],
                  Text(_ago(asInt(m['at'])), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ]),
              ]),
            ),
            if (me != null && (me.id == u.id || me.role == 'owner' || me.role == 'official'))
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz, color: AppColors.muted),
                onSelected: (_) async {
                  try {
                    await context.read<Session>().api.delete('/moments/${m['id']}');
                    widget.onDeleted();
                  } catch (e) {
                    if (context.mounted) toast(context, '$e');
                  }
                },
                itemBuilder: (_) => const [PopupMenuItem(value: 'del', child: Text('Mitayein'))],
              ),
          ]),
        ),
        if (text.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 10), child: Text(text, style: const TextStyle(fontSize: 15, height: 1.4))),
        if (img != null)
          GestureDetector(
            onDoubleTap: () => _like(fromDoubleTap: true),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _Photo(url: '$apiUrl$img'))),
            child: Stack(alignment: Alignment.center, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  constraints: const BoxConstraints(maxHeight: 420),
                  width: double.infinity,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      '$apiUrl$img',
                      fit: BoxFit.cover,
                      loadingBuilder: (_, child, p) => p == null ? child : const SizedBox(height: 240, child: Shimmer(width: double.infinity, height: 240)),
                      errorBuilder: (_, __, ___) => const SizedBox(height: 120, child: Center(child: Icon(Icons.broken_image, color: AppColors.muted))),
                    ),
                  ),
                ),
              ),
              if (heartNonce > 0) _BigHeart(key: ValueKey(heartNonce)),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
          child: Row(children: [
            IconButton(
              tooltip: liked ? 'Like hatayein' : 'Like',
              onPressed: _like,
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: Icon(liked ? Icons.favorite : Icons.favorite_border, key: ValueKey(liked), color: liked ? AppColors.mehndi : AppColors.muted),
              ),
            ),
            Text('$likes', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
            IconButton(
              tooltip: 'Comments',
              onPressed: () async {
                await showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: AppColors.surface,
                  builder: (_) => _Comments(momentId: asInt(m['id']), onAdded: () {
                    if (mounted) setState(() => comments++);
                  }),
                );
              },
              icon: const Icon(Icons.mode_comment_outlined, color: AppColors.muted),
            ),
            Text('$comments', style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ),
      ]),
    );
  }
}

class _BigHeart extends StatelessWidget {
  const _BigHeart({super.key});
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          builder: (_, t, __) {
            final scale = t < 0.3 ? Curves.easeOutBack.transform(t / 0.3) * 1.2 : 1.2 - (t - 0.3) * 0.3;
            final opacity = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3).clamp(0.0, 1.0);
            return Opacity(opacity: opacity, child: Transform.scale(scale: scale, child: const Icon(Icons.favorite, size: 96, color: Colors.white, shadows: [Shadow(color: AppColors.mehndi, blurRadius: 30)])));
          },
        ),
      );
}

class _Photo extends StatelessWidget {
  const _Photo({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black),
        body: Center(child: InteractiveViewer(child: Image.network(url))),
      );
}

class _Comments extends StatefulWidget {
  const _Comments({required this.momentId, required this.onAdded});
  final int momentId;
  final VoidCallback onAdded;
  @override
  State<_Comments> createState() => _CommentsState();
}

class _CommentsState extends State<_Comments> {
  List<Map<String, dynamic>>? list;
  final _ctrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.get('/moments/${widget.momentId}/comments');
      if (mounted) setState(() => list = (d['comments'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> _send() async {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    try {
      await context.read<Session>().api.post('/moments/${widget.momentId}/comments', {'text': t});
      widget.onAdded();
      await _load();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = list;
    return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.6,
          child: Column(children: [
            Padding(padding: const EdgeInsets.all(14), child: Text('Comments', style: display(18))),
            Expanded(
              child: l == null
                  ? const Center(child: CircularProgressIndicator())
                  : l.isEmpty
                      ? const Center(child: Text('Pehla comment aap karein', style: TextStyle(color: AppColors.muted)))
                      : ListView.builder(
                          itemCount: l.length,
                          itemBuilder: (_, i) {
                            final c = l[i];
                            final u = AppUser.fromJson(Map<String, dynamic>.from(c['user'] as Map));
                            return ListTile(
                              leading: Avatar(user: u, size: 36),
                              title: Text(u.name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: nameColor(u))),
                              subtitle: Text('${c['text']}', style: const TextStyle(color: AppColors.ivory)),
                              trailing: Text(_ago(asInt(c['at'])), style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                            );
                          },
                        ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
                child: Row(children: [
                  Expanded(child: TextField(controller: _ctrl, maxLength: 300, decoration: const InputDecoration(hintText: 'Comment likhein', counterText: ''), onSubmitted: (_) => _send())),
                  IconButton(onPressed: _send, icon: const Icon(Icons.send, color: AppColors.zari)),
                ]),
              ),
            ),
          ]),
        ),
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer();
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _ctrl = TextEditingController();
  XFile? image;
  bool busy = false;

  Future<void> _pick() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, maxHeight: 1280, imageQuality: 70);
      if (f != null && mounted) setState(() => image = f);
    } catch (e) {
      if (mounted) toast(context, 'Tasveer nahi khul saki');
    }
  }

  Future<void> _post() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty && image == null) return;
    setState(() => busy = true);
    try {
      String? dataUrl;
      if (image != null) {
        final bytes = await image!.readAsBytes();
        if (bytes.length > 500 * 1024) throw 'Tasveer bahut bari hai, chhoti chunein';
        dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      }
      if (!mounted) return;
      await context.read<Session>().api.post('/moments', {'text': text, if (dataUrl != null) 'image': dataUrl});
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        toast(context, '$e');
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Naya moment'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton(onPressed: busy ? null : _post, child: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Post')),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          if (me != null) FramedAvatar(user: me, size: 40),
          const SizedBox(width: 10),
          Text(me?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _ctrl,
          maxLines: 6,
          minLines: 3,
          maxLength: 500,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Kya chal raha hai?'),
        ),
        const SizedBox(height: 12),
        if (image != null)
          Stack(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: FutureBuilder(
                future: image!.readAsBytes(),
                builder: (_, snap) => snap.hasData ? Image.memory(snap.data!, fit: BoxFit.cover, width: double.infinity, height: 260) : const Shimmer(width: double.infinity, height: 260),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton.filled(onPressed: () => setState(() => image = null), icon: const Icon(Icons.close), style: IconButton.styleFrom(backgroundColor: Colors.black54)),
            ),
          ])
        else
          OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.add_photo_alternate), label: const Text('Tasveer lagayein')),
      ]),
    );
  }
}
