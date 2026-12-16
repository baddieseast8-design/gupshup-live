import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/room_controller.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/decor.dart';
import '../widgets/art.dart';

Map<String, dynamic>? _storeCache;

/// Sticker picker for the room. Packs above the user's SVIP level show locked.
Future<void> showStickerSheet(BuildContext context, RoomController room) => showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (_) => _StickerSheet(room: room),
    );

class _StickerSheet extends StatefulWidget {
  const _StickerSheet({required this.room});
  final RoomController room;
  @override
  State<_StickerSheet> createState() => _StickerSheetState();
}

class _StickerSheetState extends State<_StickerSheet> {
  List<Map<String, dynamic>> packs = [];
  int sel = 0;

  @override
  void initState() {
    super.initState();
    final cached = _storeCache;
    if (cached != null) packs = _packs(cached);
    _load();
  }

  List<Map<String, dynamic>> _packs(Map<String, dynamic> d) => (d['stickers'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.get('/store');
      _storeCache = d;
      if (mounted) setState(() => packs = _packs(d));
    } catch (e) {
      if (mounted && packs.isEmpty) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (packs.isEmpty) return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()));
    final p = packs[sel];
    final unlocked = p['unlocked'] == true;
    final items = (p['items'] as List).map((e) => '$e').toList();
    return SafeArea(
      child: SizedBox(
        height: 300,
        child: Column(children: [
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (var i = 0; i < packs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    selected: sel == i,
                    onSelected: (_) => setState(() => sel = i),
                    avatar: packs[i]['unlocked'] == true ? null : const Icon(Icons.lock, size: 14),
                    label: Text('${packs[i]['name']}'),
                  ),
                ),
            ]),
          ),
          if (!unlocked)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Ye pack SVIP${p['minSvip']} se khulta hai', style: const TextStyle(color: AppColors.zari, fontWeight: FontWeight.w700)),
            ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 8, crossAxisSpacing: 8),
              itemCount: items.length,
              itemBuilder: (_, i) => Opacity(
                opacity: unlocked ? 1 : 0.4,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: !unlocked
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          Navigator.pop(context);
                          final err = await widget.room.sendSticker('${p['id']}', i);
                          if (err != null) messenger.showSnackBar(SnackBar(content: Text(err)));
                        },
                  child: Container(
                    decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(16)),
                    alignment: Alignment.center,
                    child: Bobbing(amount: 2.5, delay: i * 0.13, child: Art3d(items[i], size: 50)),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
