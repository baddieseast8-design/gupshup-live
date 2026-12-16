import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../state/room_controller.dart';
import '../theme.dart';
import 'art.dart';
import 'common.dart';

/// The red pouch drawn for a lucky bag: a red velvet bag with gold coins.
class LuckyBagIcon extends StatelessWidget {
  const LuckyBagIcon({super.key, this.size = 56, this.label});
  final double size;
  final String? label;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(colors: [Color(0xFFFF4D4D), Color(0xFFB3121F), Color(0xFF6E0710)], stops: [0, 0.65, 1]),
            border: Border.all(color: AppColors.zari, width: 2),
            boxShadow: [BoxShadow(color: const Color(0xFFFF3B3B).withAlpha(120), blurRadius: size * 0.35)],
          ),
        ),
        Positioned(top: size * 0.12, child: Art3d('money_bag', size: size * 0.62)),
        if (label != null)
          Positioned(
            bottom: -size * 0.16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: AppColors.zari, borderRadius: BorderRadius.circular(8)),
              child: Text(label!, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF3A1A00))),
            ),
          ),
      ]),
    );
  }
}

/// Lucky bags waiting in the room, stacked on the right. Tap to grab.
class LuckyBagStack extends StatefulWidget {
  const LuckyBagStack({super.key, required this.controller});
  final RoomController controller;
  @override
  State<LuckyBagStack> createState() => _LuckyBagStackState();
}

class _LuckyBagStackState extends State<LuckyBagStack> with SingleTickerProviderStateMixin {
  late final Timer _tick;
  late final AnimationController _wobble = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void initState() {
    super.initState();
    // redraw for the countdown labels
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    _wobble.dispose();
    super.dispose();
  }

  Future<void> _grab(LuckyBag b) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now < b.opensAt) {
      toast(context, 'Opens in ${((b.opensAt - now) / 1000).ceil()} s');
      return;
    }
    final (coins, err) = await widget.controller.grabBag(b);
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: const Color(0xFF3A0A12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: AppColors.zari, width: 1.5)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const LuckyBagIcon(size: 84),
            const SizedBox(height: 12),
            Text('Lucky bag from ${b.from.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (err == null) ...[
              Row(mainAxisSize: MainAxisSize.min, children: [
                const CoinIcon(size: 30),
                const SizedBox(width: 6),
                Text('+${fmtCoins(coins)}', style: display(36, color: AppColors.zari)),
              ]),
              const Text('coins added to your wallet', style: TextStyle(color: AppColors.muted)),
            ] else
              Text(err, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 14),
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final bags = widget.controller.bags.where((b) => b.left > 0 && now < b.expiresAt).take(3).toList();
    if (bags.isEmpty) return const SizedBox.shrink();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (final b in bags)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: GestureDetector(
            onTap: b.grabbed ? null : () => _grab(b),
            child: AnimatedBuilder(
              animation: _wobble,
              builder: (_, child) => Transform.rotate(
                angle: b.grabbed || now < b.opensAt ? 0 : math.sin(_wobble.value * math.pi * 2) * 0.12,
                child: child,
              ),
              child: Opacity(
                opacity: b.grabbed ? 0.45 : 1,
                child: LuckyBagIcon(
                  size: 54,
                  label: now < b.opensAt ? '${((b.opensAt - now) / 1000).ceil()}s' : b.grabbed ? 'Taken' : 'Grab!',
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// Sheet to drop a lucky bag: pick the coins and how many people can grab.
Future<void> showLuckyBagSheet(BuildContext context, RoomController c) async {
  var coins = c.bagCoins.first;
  var parts = c.bagParts[1 < c.bagParts.length ? 1 : 0];
  var busy = false;
  await showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF2A0810),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const LuckyBagIcon(size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Lucky bag', style: display(22, color: AppColors.zari)),
                  const Text('People in the room grab random shares. What is left after 3 minutes comes back to you.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            const Text('Coins', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final v in c.bagCoins)
                ChoiceChip(label: Text(fmtCoins(v)), selected: coins == v, onSelected: (_) => set(() => coins = v)),
            ]),
            const SizedBox(height: 12),
            const Text('How many people', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final v in c.bagParts)
                ChoiceChip(label: Text('$v'), selected: parts == v, onSelected: (_) => set(() => parts = v)),
            ]),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        set(() => busy = true);
                        final err = await c.dropBag(coins, parts);
                        if (!sheet.mounted) return;
                        if (err != null) {
                          set(() => busy = false);
                          toast(sheet, err);
                          return;
                        }
                        Navigator.pop(sheet);
                      },
                child: Text('Drop lucky bag · ${fmtCoins(coins)} coins'),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}
