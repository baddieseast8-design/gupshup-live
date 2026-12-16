import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/billing.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/decor.dart';
import '../widgets/fx.dart';
import 'me_screen.dart';
import 'store_screen.dart';
import 'family_screen.dart';
import 'tasks_screen.dart';
import '../widgets/art.dart';
import 'svip_screen.dart';

Color _hex(String h) => Color(int.parse('FF${h.replaceFirst('#', '')}', radix: 16));

void openOfferAction(BuildContext context, String action, String target) {
  Widget? page;
  switch (action) {
    case 'recharge':
      page = const WalletScreen();
    case 'bundle':
      page = BundlesScreen(highlight: target);
    case 'store':
      page = StoreScreen(initialTab: target == 'ride' ? 1 : 0);
    case 'svip':
      page = const SvipScreen();
    case 'family':
      page = const FamilyScreen();
    case 'tasks':
      page = const TasksScreen();
  }
  if (page != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => page!));
}

/// Auto-scrolling banner of offers shown between the rooms on the home screen.
class OfferSlider extends StatefulWidget {
  const OfferSlider({super.key});
  @override
  State<OfferSlider> createState() => _OfferSliderState();
}

class _OfferSliderState extends State<OfferSlider> with SingleTickerProviderStateMixin {
  final _page = PageController(viewportFraction: 0.92);
  late final AnimationController _shine = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  List<Map<String, dynamic>> offers = [];
  int index = 0;
  Timer? _auto;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.get('/offers');
      if (!mounted) return;
      setState(() => offers = (d['offers'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList());
      _auto?.cancel();
      if (offers.length > 1) {
        _auto = Timer.periodic(const Duration(seconds: 4), (_) {
          if (!_page.hasClients || offers.isEmpty) return;
          _page.animateToPage((index + 1) % offers.length, duration: const Duration(milliseconds: 600), curve: Curves.easeInOutCubic);
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _auto?.cancel();
    _page.dispose();
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (offers.isEmpty) return const SizedBox.shrink();
    final still = reduceMotion(context);
    return Column(children: [
      SizedBox(
        // banners are 1080x420; keep that shape at the page width
        height: (MediaQuery.of(context).size.width * 0.92 - 10) / (1080 / 420),
        child: PageView.builder(
          controller: _page,
          itemCount: offers.length,
          onPageChanged: (i) => setState(() => index = i),
          itemBuilder: (_, i) {
            final o = offers[i];
            final cols = ((o['colors'] as List?) ?? const ['#6D3FE0', '#E5487D']).map((e) => _hex('$e')).toList();
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Pressable(
                onTap: () => openOfferAction(context, '${o['action']}', '${o['target'] ?? ''}'),
                scale: 0.97,
                child: '${o['image'] ?? ''}'.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(fit: StackFit.expand, children: [
                          bannerImage('${o['image']}'),
                          if (!still)
                            AnimatedBuilder(
                              animation: _shine,
                              builder: (_, __) => Positioned(
                                left: -140 + 640 * _shine.value,
                                top: -30,
                                bottom: -30,
                                width: 60,
                                child: Transform.rotate(angle: 0.35, child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white.withAlpha(0), Colors.white.withAlpha(70), Colors.white.withAlpha(0)])))),
                              ),
                            ),
                        ]),
                      )
                    : ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Stack(children: [
                    Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: cols)))),
                    // soft circles for depth
                    Positioned(right: -30, top: -40, child: _blob(140, Colors.white.withAlpha(30))),
                    Positioned(right: 50, bottom: -50, child: _blob(100, Colors.white.withAlpha(20))),
                    if (!still)
                      AnimatedBuilder(
                        animation: _shine,
                        builder: (_, __) => Positioned(
                          left: -120 + 600 * _shine.value,
                          top: -20,
                          bottom: -20,
                          width: 70,
                          child: Transform.rotate(angle: 0.35, child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white.withAlpha(0), Colors.white.withAlpha(60), Colors.white.withAlpha(0)])))),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text('${o['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: display(21, color: Colors.white)),
                            const SizedBox(height: 4),
                            Text('${o['subtitle'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withAlpha(220), fontSize: 13)),
                          ]),
                        ),
                        if ('${o['badge'] ?? ''}'.isNotEmpty)
                          Bobbing(
                            amount: 3,
                            child: Transform.rotate(
                              angle: -0.12,
                              child: Container(
                                width: 64,
                                height: 64,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFFFFE58A),
                                  boxShadow: [BoxShadow(color: Colors.black.withAlpha(60), blurRadius: 10, offset: const Offset(0, 4))],
                                ),
                                child: Text('${o['badge']}', style: display(18, color: const Color(0xFF5A2A00))),
                              ),
                            ),
                          ),
                      ]),
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < offers.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == index ? AppColors.zari : Colors.white24, borderRadius: BorderRadius.circular(3)),
          ),
      ]),
    ]);
  }

  Widget _blob(double s, Color c) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: c));
}

// ---------------------------------------------------------------------------
// Bundles sold through Google Play
// ---------------------------------------------------------------------------

class BundlesScreen extends StatefulWidget {
  const BundlesScreen({super.key, this.highlight});
  final String? highlight;
  @override
  State<BundlesScreen> createState() => _BundlesScreenState();
}

class _BundlesScreenState extends State<BundlesScreen> {
  List<Map<String, dynamic>>? bundles;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.get('/offers');
      final list = (d['bundles'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      await Billing.instance.load(list.map((b) => '${b['productId']}').toSet());
      if (mounted) setState(() => bundles = list);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = bundles;
    return Scaffold(
      appBar: AppBar(title: const Text('Bundles aur offers')),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (_, i) => _BundleCard(b: list[i], highlight: list[i]['productId'] == widget.highlight, index: i),
            ),
    );
  }
}

class _BundleCard extends StatelessWidget {
  const _BundleCard({required this.b, required this.highlight, required this.index});
  final Map<String, dynamic> b;
  final bool highlight;
  final int index;

  static const _palettes = [
    [Color(0xFFE5487D), Color(0xFFF2B544)],
    [Color(0xFF6D3FE0), Color(0xFF27C2B0)],
    [Color(0xFF1E9E8F), Color(0xFF3B5BDB)],
    [Color(0xFF8E1C2E), Color(0xFFF2B544)],
  ];

  @override
  Widget build(BuildContext context) {
    final cols = _palettes[index % _palettes.length];
    final pid = '${b['productId']}';
    final price = Billing.instance.products[pid]?.price;
    final coins = asInt(b['coins']);
    final worth = asInt(b['worth']);
    final off = worth > 0 ? (100 - coins * 100 / worth).round() : 0;
    final items = (b['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final svip = b['svip'] == null ? null : Map<String, dynamic>.from(b['svip'] as Map);
    final me = context.watch<Session>().me!;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [cols[0].withAlpha(150), AppColors.surface, cols[1].withAlpha(90)]),
        border: Border.all(color: highlight ? AppColors.zari : cols[1].withAlpha(140), width: highlight ? 2.5 : 1),
        boxShadow: highlight ? [BoxShadow(color: AppColors.zari.withAlpha(80), blurRadius: 20)] : null,
      ),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${b['title']}', style: display(22))),
          if ('${b['tag'] ?? ''}'.isNotEmpty) Pill('${b['tag']}', color: cols[0], fontSize: 12),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 96,
          child: Row(children: [
            for (final it in items)
              Expanded(
                child: Column(children: [
                  Expanded(
                    child: Center(
                      child: it['kind'] == 'frame'
                          ? DecorFrame(frameId: '${it['id']}', size: 52, child: Avatar(user: me, size: 52))
                          : Bobbing(child: rideArt('${it['id']}', 64)),
                    ),
                  ),
                  Text('${it['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  Text('${it['days']} din', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                ]),
              ),
            if (svip != null)
              Expanded(
                child: Column(children: [
                  Expanded(
                    child: Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(colors: svipFrameColors[(asInt(svip['level']) - 1).clamp(0, 7)] + [svipFrameColors[(asInt(svip['level']) - 1).clamp(0, 7)][0]]),
                        ),
                        child: Text('V${svip['level']}', style: display(20, color: Colors.white)),
                      ),
                    ),
                  ),
                  Text('SVIP${svip['level']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  Text('${svip['days']} din', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          const CoinIcon(size: 24),
          const SizedBox(width: 4),
          Text(fmt(coins), style: display(22, color: AppColors.zari)),
          const SizedBox(width: 8),
          if (worth > 0) Text('Qeemat ${fmt(worth)}', style: const TextStyle(color: AppColors.muted, decoration: TextDecoration.lineThrough, fontSize: 12)),
          const Spacer(),
          if (off > 0) Text('$off% bachat', style: const TextStyle(color: AppColors.firozi, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () async {
              final err = await Billing.instance.buy(pid);
              if (err != null && context.mounted) toast(context, err);
            },
            child: Text(price == null ? 'Google Play se kharidein' : 'Kharidein · $price'),
          ),
        ),
      ]),
    );
  }
}
