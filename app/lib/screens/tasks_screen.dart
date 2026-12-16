import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import '../widgets/art.dart';

/// Rozana inaam: 7-day check-in and daily tasks with gold rewards.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  Map<String, dynamic>? data;
  bool busy = false;
  int? burst; // index of the check-in card that just got claimed

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.get('/tasks');
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> _do(String path, String Function(Map<String, dynamic>) ok, {int? cardIndex}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final r = await context.read<Session>().api.post(path);
      if (!mounted) return;
      context.read<Session>().setCoins(asInt(r['balance']));
      setState(() => burst = cardIndex);
      toast(context, ok(r));
      await _load();
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static const _icons = {'room': Icons.meeting_room, 'mic': Icons.mic, 'gift': Icons.card_giftcard, 'chat': Icons.chat_bubble, 'moment': Icons.photo_camera};
  static const _colors = {'room': AppColors.firozi, 'mic': Color(0xFF9B6BFF), 'gift': AppColors.mehndi, 'chat': Color(0xFF6FB6FF), 'moment': AppColors.zari};

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(title: const Text('Daily rewards')),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.zari,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                _checkin(Map<String, dynamic>.from(d['checkin'] as Map)),
                const SizedBox(height: 20),
                Text('Daily tasks', style: display(20)),
                const SizedBox(height: 4),
                const Text('Finish tasks to earn gold. New tasks every night at 12.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                const SizedBox(height: 12),
                for (final t in (d['tasks'] as List).map((e) => Map<String, dynamic>.from(e as Map))) _task(t),
              ]),
            ),
    );
  }

  Widget _checkin(Map<String, dynamic> c) {
    final rewards = (c['rewards'] as List).map(asInt).toList();
    final streak = asInt(c['streak']);
    final done = c['doneToday'] == true;
    final todayIndex = asInt(c['todayIndex']);
    // how many cards in this 7-day cycle are already collected
    final collected = streak == 0 ? 0 : ((streak - 1) % 7) + 1;
    final shownCollected = done ? collected : (streak % 7 == 0 && streak > 0 ? 0 : collected);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B2A7A), Color(0xFF241552), Color(0xFF3A1A3F)]),
        border: Border.all(color: const Color(0xFF6B5530)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Check-in', style: display(22))),
          Pill('$streak days in a row', color: AppColors.mehndi, fontSize: 12),
        ]),
        const SizedBox(height: 4),
        const Text('Come every day and the reward grows. Miss a day and you start again from day 1.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
        const SizedBox(height: 14),
        SizedBox(
          height: 96,
          child: Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                flex: i == 6 ? 2 : 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _dayCard(i, rewards[i], got: i < shownCollected, today: !done && i == todayIndex),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: done || busy ? null : () => _do('/tasks/checkin', (r) => '+${fmt(asInt(r['coins']))} gold received!', cardIndex: todayIndex),
            child: Text(done ? 'Done for today, come back tomorrow' : 'Check in · +${fmt(rewards[todayIndex])} gold'),
          ),
        ),
      ]),
    );
  }

  Widget _dayCard(int i, int coins, {required bool got, required bool today}) {
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: got ? AppColors.zari.withAlpha(50) : today ? AppColors.raised : Colors.white.withAlpha(12),
        border: Border.all(color: today ? AppColors.zari : got ? AppColors.zari.withAlpha(120) : Colors.white12, width: today ? 2 : 1),
        boxShadow: today ? [BoxShadow(color: AppColors.zari.withAlpha(90), blurRadius: 14)] : null,
      ),
      child: Stack(alignment: Alignment.center, children: [
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Day ${i + 1}', style: const TextStyle(fontSize: 10, color: AppColors.muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Art3d(i == 6 ? 'money_bag' : 'coin', size: i == 6 ? 40 : 28),
          const SizedBox(height: 2),
          Text(fmt(coins), style: TextStyle(fontSize: i == 6 ? 13 : 11, fontWeight: FontWeight.w800, color: AppColors.ivory)),
        ]),
        if (got) const Positioned(right: 3, top: 3, child: Icon(Icons.check_circle, size: 14, color: AppColors.firozi)),
      ]),
    );
    if (burst == i && !reduceMotion(context)) {
      return TweenAnimationBuilder<double>(
        key: ValueKey('burst-$i-${data.hashCode}'),
        tween: Tween(begin: 0.7, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: Curves.elasticOut,
        builder: (_, s, child) => Transform.scale(scale: s, child: child),
        child: card,
      );
    }
    return today && !reduceMotion(context) ? _Pulse(child: card) : card;
  }

  Widget _task(Map<String, dynamic> t) {
    final icon = _icons[t['icon']] ?? Icons.task_alt;
    final color = _colors[t['icon']] ?? AppColors.zari;
    final progress = asInt(t['progress']);
    final target = asInt(t['target']);
    final done = t['done'] == true;
    final claimed = t['claimed'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color.withAlpha(40), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: target == 0 ? 0 : progress / target),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 6, backgroundColor: Colors.white12, valueColor: AlwaysStoppedAnimation(color)),
              ),
            ),
            const SizedBox(height: 4),
            Text('$progress / $target  ·  +${fmt(asInt(t['reward']))} gold', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
        const SizedBox(width: 10),
        claimed
            ? const Pill('Claimed', color: AppColors.raised)
            : FilledButton(
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14), visualDensity: VisualDensity.compact),
                onPressed: done && !busy ? () => _do('/tasks/${t['id']}/claim', (r) => '+${fmt(asInt(r['coins']))} gold') : null,
                child: Text(done ? 'Claim' : 'Pending'),
              ),
      ]),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(scale: Tween(begin: 1.0, end: 1.06).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)), child: widget.child);
}
