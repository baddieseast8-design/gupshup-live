import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _tierBg = [Color(0xFF3A2010), Color(0xFF0C3A3A), Color(0xFF082E1A), Color(0xFF08304D), Color(0xFF0F2266), Color(0xFF3A1258), Color(0xFF6A2410), Color(0xFF5A0A12)];
const _tierAccent = [Color(0xFF8B5A2B), Color(0xFF1F8A7E), Color(0xFF1E8A4C), Color(0xFF2490C9), Color(0xFF2F55D4), Color(0xFF8B3FD9), Color(0xFFD9531E), Color(0xFFC81E2E)];
const _perkNames = {'color_name': 'Color Name', 'frame': 'Avatar Frame', 'chat_bubble': 'Chat Bubble', 'entry_float': 'Entry Float', 'mic_wave': 'Mic Wave'};

class SvipScreen extends StatefulWidget {
  const SvipScreen({super.key});
  @override
  State<SvipScreen> createState() => _SvipScreenState();
}

class _SvipScreenState extends State<SvipScreen> {
  bool _queen = false;
  int _tier = 1;
  Map<String, dynamic>? _data;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await context.read<Session>().api.get('/svip');
    final mine = asInt((res['mine'] as Map)['level']);
    setState(() {
      _data = res;
      if (mine > 0) _tier = mine;
    });
  }

  Future<int?> _askSid() async {
    final t = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kis ko bhejna hai? (SID)'),
        content: TextField(controller: t, keyboardType: TextInputType.number),
        actions: [FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Bhejein'))],
      ),
    );
    return v == null ? null : int.tryParse(v);
  }

  Future<void> _buy({int? toSid}) async {
    final s = context.read<Session>();
    setState(() => _busy = true);
    try {
      final res = _queen
          ? await s.api.post('/svip/queen', {'toSid': toSid})
          : await s.api.post('/svip/purchase', {'level': _tier, if (toSid != null) 'toSid': toSid});
      s.setCoins(asInt(res['coins']));
      await s.refresh();
      await _load();
      if (mounted) toast(context, 'Ho gaya!');
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final tiers = (d['tiers'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final tier = tiers[_tier - 1];
    final mine = Map<String, dynamic>.from(d['mine'] as Map);
    final active = asInt(mine['level']) == _tier && mine['until'] != null;
    final price = _queen ? asInt(d['queenPrice']) : asInt(tier['price']);
    return Scaffold(
      backgroundColor: _queen ? const Color(0xFF3A0A12) : _tierBg[_tier - 1],
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(onPressed: () => setState(() => _queen = true), child: Text('Queen', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _queen ? Colors.white : Colors.white54))),
          const SizedBox(width: 16),
          TextButton(onPressed: () => setState(() => _queen = false), child: Text('SVIP', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: !_queen ? Colors.white : Colors.white54))),
        ]),
      ),
      body: ListView(children: [
        if (!_queen) ...[
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final t in tiers)
                TextButton(
                  onPressed: () => setState(() => _tier = asInt(t['level'])),
                  child: Text('SVIP${t['level']}', style: TextStyle(fontWeight: FontWeight.w800, color: _tier == asInt(t['level']) ? const Color(0xFFFFD34D) : Colors.white60)),
                ),
            ]),
          ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 160,
              height: 176,
              decoration: BoxDecoration(color: _tierAccent[_tier - 1], borderRadius: const BorderRadius.vertical(top: Radius.circular(80), bottom: Radius.circular(70)), border: Border.all(color: const Color(0xFFE8B64C), width: 5)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text((tier['name'] ?? '') as String, style: const TextStyle(color: Color(0xFFFFF7E0), fontWeight: FontWeight.w700)),
                Text('SVIP$_tier', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Color(0xFFFFE58A))),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Center(child: Text(active ? 'Validity: ${(mine['until'] as String).substring(0, 10)} tak' : 'Abhi active nahi', style: const TextStyle(fontWeight: FontWeight.w700))),
          const SizedBox(height: 18),
          const Center(child: Text('SVIP Privileges', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in (d['perks'] as List))
                Container(
                  width: (MediaQuery.of(context).size.width - 44) / 3,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white24)),
                  child: Column(children: [
                    CircleAvatar(radius: 22, backgroundColor: _tierAccent[_tier - 1]),
                    const SizedBox(height: 8),
                    Text(_perkNames[p] ?? '$p', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFF3E3C3))),
                  ]),
                ),
            ]),
          ),
        ] else ...[
          const SizedBox(height: 18),
          Center(
            child: Container(
              width: 150,
              height: 150,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF7F1D1D), border: Border.all(color: const Color(0xFFFBBF24), width: 5)),
              child: const Text('Queen', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: Color(0xFFFDE68A))),
            ),
          ),
          const SizedBox(height: 16),
          const Center(child: Text('Queen Privileges', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFFFCD34D)))),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Queen frame, wave, label, special naam, bubble aur profile 30 din ke liye. Bhejne wale (supporter) ko SVIP7 30 din milta hai.', textAlign: TextAlign.center, style: TextStyle(height: 1.5)),
          ),
        ],
        const SizedBox(height: 120),
      ]),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(14, 14, 14, 14 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(color: Color(0xFF8A6A3E), borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        child: Row(children: [
          Expanded(child: Text('${fmt(price)} / ${_queen ? 'mahina' : '30 din'}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFFFFE58A)))),
          OutlinedButton(
            onPressed: _busy
                ? null
                : () async {
                    final sid = await _askSid();
                    if (sid != null) await _buy(toSid: sid);
                  },
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFDE68A), side: const BorderSide(color: Color(0xFFFDE68A), width: 2), minimumSize: const Size(80, 46)),
            child: const Text('Send', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          if (!_queen) ...[
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _busy ? null : () => _buy(),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFDE7B0), foregroundColor: const Color(0xFF3A2400), minimumSize: const Size(100, 46)),
              child: Text(active ? 'Renew' : 'Purchase'),
            ),
          ],
        ]),
      ),
    );
  }
}
