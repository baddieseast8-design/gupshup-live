import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';

// ---------------------------------------------------------------------------
// Kamai center: host, agency, BD, super admin and reseller earnings, all
// calculated on the server from the policy tables.
// ---------------------------------------------------------------------------

String usd(dynamic v) {
  final n = v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
  return '\$${n.toStringAsFixed(2)}';
}

double _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _l(dynamic v) => v is List ? v.map(_m).toList() : <Map<String, dynamic>>[];

const _goldGrad = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B2A7A), Color(0xFF241552), Color(0xFF3A1A3F)]);

class EarningsScreen extends StatelessWidget {
  const EarningsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me!;
    void go(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    final tiles = <Widget>[
      _HubTile(icon: Icons.mic_external_on, color: AppColors.firozi, title: 'Host center', sub: 'Is hafte ka level, mic time aur salary', onTap: () => go(const HostCenterScreen())),
      if (me.role == 'agency') _HubTile(icon: Icons.groups_2, color: AppColors.zari, title: 'Agency salary bill', sub: 'Hosts ki kamai aur agent salary', onTap: () => go(AgencyBillScreen(sid: me.sid))),
      if (me.role == 'bd') _HubTile(icon: Icons.handshake, color: AppColors.mehndi, title: 'BD salary bill', sub: 'Mahana agency income aur commission', onTap: () => go(const BdBillScreen())),
      if (me.role == 'superadmin') _HubTile(icon: Icons.workspace_premium, color: const Color(0xFFFFD36E), title: 'Super Admin bill', sub: 'Level, commission aur recruit rewards', onTap: () => go(const SuperAdminBillScreen())),
      if (me.isReseller || me.role == 'superadmin') _HubTile(icon: Icons.storefront, color: const Color(0xFF6FB6FF), title: 'Reseller center', sub: me.isReseller ? 'Gold bechna, salary dena, recharge history' : 'Reseller banana aur recharge darj karna', onTap: () => go(const ResellerCenterScreen())),
      _HubTile(icon: Icons.receipt_long, color: const Color(0xFF8FE39B), title: 'Meri salary slips', sub: 'Band hue hafte aur mahine', onTap: () => go(const SettlementsScreen())),
      _HubTile(icon: Icons.menu_book, color: AppColors.muted, title: 'Policy', sub: 'Host, agency, BD, Super Admin aur reseller rules', onTap: () => go(const PolicyScreen())),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Kamai center')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        _BalanceHero(me: me),
        const SizedBox(height: 18),
        for (var i = 0; i < tiles.length; i++) _Stagger(index: i, child: tiles[i]),
      ]),
    );
  }
}

class _BalanceHero extends StatelessWidget {
  const _BalanceHero({required this.me});
  final AppUser me;
  @override
  Widget build(BuildContext context) {
    Widget cell(String label, int v, Color c, IconData icon) => Expanded(
          child: Column(children: [
            Icon(icon, color: c, size: 22),
            const SizedBox(height: 4),
            Text(fmt(v), style: display(20, color: AppColors.ivory)),
            Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      decoration: BoxDecoration(gradient: _goldGrad, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppColors.adminBorder.withValues(alpha: 0.6))),
      child: Row(children: [
        cell('Gold', me.coins, AppColors.zari, Icons.monetization_on),
        cell('Diamonds', me.diamonds, const Color(0xFF6FB6FF), Icons.diamond),
        cell('Beans', me.beans, const Color(0xFF8FE39B), Icons.grain),
      ]),
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({required this.icon, required this.color, required this.title, required this.sub, required this.onTap});
  final IconData icon;
  final Color color;
  final String title;
  final String sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Pressable(
          onTap: onTap,
          scale: 0.97,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: display(18)),
                  Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ]),
          ),
        ),
      );
}

/// Slides list items in one after another, once, when the screen opens.
class _Stagger extends StatelessWidget {
  const _Stagger({required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + index * 60),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: c)),
      child: child,
    );
  }
}

/// Loads JSON from the server with a week/month switch, pull to refresh and retry.
class _Loader extends StatefulWidget {
  const _Loader({required this.path, required this.builder, this.periods = const ['this', 'last'], this.labels = const ['Ye hafta', 'Pichla hafta'], this.query = const {}});
  final String path;
  final List<String> periods;
  final List<String> labels;
  final Map<String, dynamic> query;
  final Widget Function(BuildContext, Map<String, dynamic>, VoidCallback reload) builder;
  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  int sel = 0;
  Map<String, dynamic>? data;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final q = {...widget.query};
      if (widget.periods.isNotEmpty) q['period'] = widget.periods[sel];
      final d = await context.read<Session>().api.get(widget.path, q);
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (error != null) {
      body = ListView(children: [
        const SizedBox(height: 120),
        Center(child: Text(error!, style: const TextStyle(color: AppColors.muted))),
        const SizedBox(height: 12),
        Center(child: FilledButton(onPressed: _load, child: const Text('Dobara koshish'))),
      ]);
    } else if (data == null) {
      body = ListView(padding: const EdgeInsets.all(16), children: const [
        Shimmer(width: double.infinity, height: 180, radius: 24),
        SizedBox(height: 12),
        Shimmer(width: double.infinity, height: 90),
        SizedBox(height: 12),
        Shimmer(width: double.infinity, height: 90),
      ]);
    } else {
      body = widget.builder(context, data!, _load);
    }
    return Column(children: [
      if (widget.periods.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [for (var i = 0; i < widget.labels.length; i++) ButtonSegment(value: i, label: Text(widget.labels[i]))],
            selected: {sel},
            onSelectionChanged: (v) {
              setState(() {
                sel = v.first;
                data = null;
              });
              _load();
            },
          ),
        ),
      Expanded(child: RefreshIndicator(onRefresh: _load, color: AppColors.zari, child: body)),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Host center
// ---------------------------------------------------------------------------

class HostCenterScreen extends StatelessWidget {
  const HostCenterScreen({super.key, this.sid});
  final int? sid;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Host center')),
        body: _Loader(
          path: '/earnings/host',
          query: sid == null ? const {} : {'sid': sid},
          builder: (context, d, _) {
            final time = _m(d['time']);
            final next = d['nextLevel'] == null ? null : _m(d['nextLevel']);
            final info = d['levelInfo'] == null ? null : _m(d['levelInfo']);
            final coins = asInt(d['coinsReceived']);
            final level = asInt(d['level']);
            final prevTarget = info == null ? 0 : asInt(info['coinTarget']);
            final nextTarget = next == null ? coins : asInt(next['coinTarget']);
            final progress = next == null ? 1.0 : ((coins - prevTarget) / math.max(1, nextTarget - prevTarget)).clamp(0.0, 1.0);
            final hours = (d['dayHours'] as List? ?? const []).map(_d).toList();
            return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              Text('Hafta: ${d['period'] ?? ''}', style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: _goldGrad, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppColors.adminBorder.withValues(alpha: 0.6))),
                child: Row(children: [
                  _LevelRing(level: level, progress: progress.toDouble()),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Mili hui gold', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      _CountUp(value: coins, style: display(30, color: AppColors.zari)),
                      const SizedBox(height: 6),
                      Text(
                        next == null ? 'Sab se ooncha level mil gaya' : 'Level ${next['level']} ke liye ${fmt(nextTarget - coins)} gold aur',
                        style: const TextStyle(color: AppColors.ivory, fontSize: 13),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              _Card(
                title: 'Mic time',
                trailing: Pill(time['met'] == true ? 'Shart poori' : 'Shart baqi', color: time['met'] == true ? AppColors.firozi : AppColors.raised),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _DayBars(hours: hours),
                  const SizedBox(height: 10),
                  Text('${time['validDays'] ?? 0}/5 valid din · ${time['validHours'] ?? 0}/10 ghante', style: const TextStyle(color: AppColors.ivory)),
                  const Text('Valid din = kam az kam 2 ghante mic par. Work bonus ke liye 5 din aur 10 ghante zaroori.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                ]),
              ),
              const SizedBox(height: 12),
              _Card(
                title: 'Is hafte ki salary',
                child: Column(children: [
                  _row('Host salary', usd(d['hostUsd']), strong: true),
                  _row('Is mein work bonus', usd(d['workBonusUsd'])),
                  _row('Agent ki salary', usd(d['agentUsd'])),
                  if (info != null) _row('Level $level target', '${fmt(asInt(info['coinTarget']))} gold'),
                ]),
              ),
            ]);
          },
        ),
      );
}

class _LevelRing extends StatelessWidget {
  const _LevelRing({required this.level, required this.progress});
  final int level;
  final double progress;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress),
        duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, p, __) => SizedBox(
          width: 92,
          height: 92,
          child: CustomPaint(
            painter: _RingPainter(p),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('LV', style: display(13, color: AppColors.muted)),
                Text('$level', style: display(32, color: AppColors.ivory)),
              ]),
            ),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.p);
  final double p;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(5);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = const Color(0x33FFFFFF));
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * p, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(colors: [AppColors.zari, AppColors.mehndi, AppColors.zari]).createShader(rect));
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.p != p;
}

class _CountUp extends StatelessWidget {
  const _CountUp({required this.value, required this.style});
  final int value;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text(fmt(v.round()), style: style),
      );
}

class _DayBars extends StatelessWidget {
  const _DayBars({required this.hours});
  final List<double> hours;
  static const _days = ['Pir', 'Mangal', 'Budh', 'Jum\'rat', 'Juma', 'Hafta', 'Itwar'];
  @override
  Widget build(BuildContext context) {
    final maxH = math.max(4.0, hours.fold<double>(0, (a, b) => math.max(a, b)));
    return SizedBox(
      height: 110,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text(i < hours.length ? hours[i].toStringAsFixed(1) : '0', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
              const SizedBox(height: 2),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: i < hours.length ? hours[i] / maxH : 0),
                duration: reduceMotion(context) ? Duration.zero : Duration(milliseconds: 500 + i * 70),
                curve: Curves.easeOutBack,
                builder: (_, f, __) => Container(
                  width: 18,
                  height: 6 + 64 * f.clamp(0.0, 1.0).toDouble(),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: i < hours.length && hours[i] >= 2 ? AppColors.firozi : AppColors.raised,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(_days[i], style: const TextStyle(fontSize: 10, color: AppColors.muted), overflow: TextOverflow.clip, maxLines: 1),
            ]),
          ),
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(title, style: display(18))), if (trailing != null) trailing!]),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

Widget _row(String a, String b, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(a, style: TextStyle(color: strong ? AppColors.ivory : AppColors.muted))),
        Text(b, style: strong ? display(20, color: AppColors.zari) : const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
      ]),
    );

Widget _personRow(BuildContext context, Map<String, dynamic> u, String right, {String? sub, VoidCallback? onTap}) {
  final user = AppUser.fromJson(u);
  return ListTile(
    contentPadding: EdgeInsets.zero,
    onTap: onTap,
    leading: Avatar(user: user, size: 42),
    title: Text(user.name, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(sub ?? 'ID ${user.sid}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
    trailing: Text(right, style: display(17, color: AppColors.zari)),
  );
}

// ---------------------------------------------------------------------------
// Agency, BD and Super Admin bills
// ---------------------------------------------------------------------------

class AgencyBillScreen extends StatelessWidget {
  const AgencyBillScreen({super.key, required this.sid});
  final int sid;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Agency salary bill')),
        body: _Loader(
          path: '/earnings/agency',
          query: {'sid': sid},
          builder: (context, d, _) {
            final s = _m(d['settlement']);
            final hosts = _l(d['hosts']);
            final inCoins = s['payIn'] == 'coins';
            return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              _TotalHero(label: 'Agent salary (${d['period'] ?? ''})', amount: usd(s['usd']), note: inCoins ? '\$20 se kam: ${fmt(asInt(s['coins']))} gold mein milegi' : 'USD mein milegi'),
              const SizedBox(height: 12),
              _Card(
                title: 'Hosts (${hosts.length})',
                child: hosts.isEmpty
                    ? const Text('Abhi koi host nahi', style: TextStyle(color: AppColors.muted))
                    : Column(children: [
                        for (final h in hosts)
                          _personRow(context, _m(h['host']), usd(h['agentUsd']),
                              sub: 'LV ${h['level']} · ${fmt(asInt(h['coinsReceived']))} gold · host ${usd(h['hostUsd'])}',
                              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HostCenterScreen(sid: asInt(_m(h['host'])['sid']))))),
                      ]),
              ),
            ]);
          },
        ),
      );
}

class _TotalHero extends StatelessWidget {
  const _TotalHero({required this.label, required this.amount, this.note});
  final String label;
  final String amount;
  final String? note;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: _goldGrad, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppColors.adminBorder.withValues(alpha: 0.6))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 4),
          Text(amount, style: display(40, color: AppColors.zari)),
          if (note != null) Text(note!, style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
        ]),
      );
}

const _monthPeriods = ['this', 'last'];
const _monthLabels = ['Ye mahina', 'Pichla mahina'];

class BdBillScreen extends StatelessWidget {
  const BdBillScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('BD salary bill')),
        body: _Loader(
          path: '/earnings/bd',
          periods: _monthPeriods,
          labels: _monthLabels,
          builder: (context, d, _) {
            final p = _m(d['pay']);
            final ags = _l(d['agencies']);
            return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              _TotalHero(label: 'Kul salary (${d['month'] ?? ''})', amount: usd(p['total']), note: 'Level ${p['level'] ?? 0}'),
              const SizedBox(height: 12),
              _Card(title: 'Hisaab', child: Column(children: [
                _row('Agencies ki income', usd(p['income'])),
                _row('Fixed salary', usd(p['fixedSalary'])),
                _row('Commission ${(_d(p['commissionRate']) * 100).toStringAsFixed(0)}%', usd(p['commission'])),
                const Text('\$20 se kam income wali agency shamil nahi hoti.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ])),
              const SizedBox(height: 12),
              _Card(title: 'Agencies (${ags.length})', child: Column(children: [
                for (final a in ags) _personRow(context, _m(a['agency']), usd(a['usd']), onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AgencyBillScreen(sid: asInt(_m(a['agency'])['sid']))))),
                if (ags.isEmpty) const Text('Abhi koi agency nahi', style: TextStyle(color: AppColors.muted)),
              ])),
            ]);
          },
        ),
      );
}

class SuperAdminBillScreen extends StatelessWidget {
  const SuperAdminBillScreen({super.key});

  Future<void> _settle(BuildContext context, String type, VoidCallback reload) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(type == 'week' ? 'Pichla hafta band karein?' : 'Pichla mahina band karein?'),
        content: Text(type == 'week'
            ? 'Har host aur agency ki salary slip ban jayegi. \$20 se kam wali agencies ko gold foran mil jayega.'
            : 'Har BD aur Super Admin ki salary slip ban jayegi aur recruit reward gold/beans mil jayenge.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Nahi')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Band karein')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final r = await context.read<Session>().api.post('/earnings/settle', {'type': type, 'period': 'last'});
      if (context.mounted) toast(context, '${r['created']} nayi slips bani');
      reload();
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Super Admin bill')),
        body: _Loader(
          path: '/earnings/superadmin',
          periods: _monthPeriods,
          labels: _monthLabels,
          builder: (context, d, reload) {
            final p = _m(d['pay']);
            final rc = _m(p['recruit']);
            final ags = _l(d['agencies']);
            return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              _TotalHero(label: 'Kul salary (${d['month'] ?? ''})', amount: usd(p['total']), note: 'Level ${p['level'] ?? 0}'),
              const SizedBox(height: 12),
              _Card(title: 'Hisaab', child: Column(children: [
                _row('Sab agencies ki income', usd(p['income'])),
                _row('Fixed salary', usd(p['fixedSalary'])),
                _row('Commission ${(_d(p['commissionRate']) * 100).toStringAsFixed(0)}%', usd(p['commission'])),
              ])),
              const SizedBox(height: 12),
              _Card(
                title: 'Recruit reward',
                trailing: Pill('LV ${rc['level'] ?? 0}', color: AppColors.mehndi),
                child: Column(children: [
                  _row('Seedhi agencies ki income', usd(rc['income'])),
                  _row('Gold', fmt(asInt(rc['coins']))),
                  _row('Beans', fmt(asInt(rc['beans']))),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: OutlinedButton.icon(onPressed: () => _settle(context, 'week', reload), icon: const Icon(Icons.lock_clock), label: const Text('Hafta band'))),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton.icon(onPressed: () => _settle(context, 'month', reload), icon: const Icon(Icons.event_available), label: const Text('Mahina band'))),
              ]),
              const SizedBox(height: 12),
              _Card(title: 'Agencies (${ags.length})', child: Column(children: [
                for (final a in ags) _personRow(context, _m(a['agency']), usd(a['usd']), sub: 'BD: ${_m(a['bd'])['name'] ?? 'Seedhi'}', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AgencyBillScreen(sid: asInt(_m(a['agency'])['sid']))))),
                if (ags.isEmpty) const Text('Abhi koi agency nahi', style: TextStyle(color: AppColors.muted)),
              ])),
            ]);
          },
        ),
      );
}

// ---------------------------------------------------------------------------
// Salary slips
// ---------------------------------------------------------------------------

class SettlementsScreen extends StatelessWidget {
  const SettlementsScreen({super.key});
  static const _kinds = {'host': 'Host salary', 'agency': 'Agency salary', 'bd': 'BD salary', 'superadmin': 'Super Admin salary', 'recruit': 'Recruit reward'};
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Meri salary slips')),
        body: _Loader(
          path: '/earnings/settlements',
          periods: const [],
          labels: const [],
          builder: (context, d, _) {
            final rows = _l(d['settlements']);
            if (rows.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 140),
                Icon(Icons.receipt_long, size: 48, color: AppColors.muted),
                SizedBox(height: 10),
                Center(child: Text('Hafta ya mahina band hone par slip yahan aayegi', style: TextStyle(color: AppColors.muted))),
              ]);
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final s = rows[i];
                final paid = s['status'] == 'paid';
                final parts = <String>[
                  if (_d(s['usd']) > 0) usd(s['usd']),
                  if (asInt(s['coins']) > 0) '${fmt(asInt(s['coins']))} gold',
                  if (asInt(s['beans']) > 0) '${fmt(asInt(s['beans']))} beans',
                ];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_kinds[s['kind']] ?? '${s['kind']}', style: display(17)),
                        Text('${s['period_type'] == 'week' ? 'Hafta' : 'Mahina'} ${s['period_key']}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(parts.isEmpty ? '-' : parts.join(' + '), style: const TextStyle(color: AppColors.zari, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                    Pill(paid ? 'Mil gayi' : 'Baqi', color: paid ? AppColors.firozi : AppColors.raised),
                  ]),
                );
              },
            );
          },
        ),
      );
}

// ---------------------------------------------------------------------------
// Reseller center
// ---------------------------------------------------------------------------

class ResellerCenterScreen extends StatefulWidget {
  const ResellerCenterScreen({super.key});
  @override
  State<ResellerCenterScreen> createState() => _ResellerCenterScreenState();
}

class _ResellerCenterScreenState extends State<ResellerCenterScreen> {
  Map<String, dynamic>? data;
  Map<String, dynamic>? policy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    try {
      final r = await Future.wait([api.get('/reseller/me'), api.get('/earnings/policy')]);
      if (mounted) {
        setState(() {
          data = r[0];
          policy = _m(r[1]['reseller']);
        });
      }
      if (mounted) await context.read<Session>().refresh();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> _post(String path, Map<String, dynamic> body, String Function(Map<String, dynamic>) ok) async {
    try {
      final r = await context.read<Session>().api.post(path, body);
      if (!mounted) return;
      toast(context, ok(r));
      _load();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me!;
    final p = policy;
    final d = data;
    return Scaffold(
      appBar: AppBar(title: const Text('Reseller center')),
      body: d == null || p == null
          ? ListView(padding: const EdgeInsets.all(16), children: const [Shimmer(width: double.infinity, height: 160, radius: 24)])
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.zari,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                if (me.isReseller) ...[
                  _TotalHero(
                    label: me.resellerType == 'public' ? 'Public reseller' : 'Private reseller',
                    amount: '${fmt(me.coins)} gold',
                    note: me.resellerSuspended ? 'Suspend hai: Super Admin se rabta karein' : 'Bechne ka rate: ${fmt(asInt(_m(p['sellRange'])['min']))}–${fmt(asInt(_m(p['sellRange'])['max']))} gold per \$1',
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: FilledButton.icon(onPressed: me.resellerSuspended ? null : () => _sellSheet(p), icon: const Icon(Icons.send), label: const Text('Gold bechein'))),
                    const SizedBox(width: 10),
                    Expanded(child: OutlinedButton.icon(onPressed: me.resellerSuspended ? null : () => _salarySheet(p), icon: const Icon(Icons.payments), label: const Text('Salary dein'))),
                  ]),
                  const SizedBox(height: 12),
                ],
                if (me.role == 'superadmin') ...[
                  _Card(title: 'Super Admin', child: Column(children: [
                    ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_add, color: AppColors.zari), title: const Text('Reseller banayein'), onTap: () => _grantSheet(p)),
                    ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.add_card, color: AppColors.zari), title: const Text('Recharge darj karein'), subtitle: const Text('USD/USDT mil jane ke baad'), onTap: () => _rechargeSheet(p)),
                    ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.block, color: AppColors.mehndi), title: const Text('Suspend / bahal karein'), onTap: _suspendSheet),
                  ])),
                  const SizedBox(height: 12),
                ],
                _Card(title: 'Bikri', child: Column(children: [
                  for (final s in _l(d['sales']))
                    _row('${s['buyer_name']} (${s['buyer_sid']})${asInt(s['fine']) > 0 ? ' · jurmana' : ''}', '${fmt(asInt(s['coins']))} @ ${fmt(asInt(s['rate']))}'),
                  if (_l(d['sales']).isEmpty) const Text('Abhi koi bikri nahi', style: TextStyle(color: AppColors.muted)),
                ])),
                const SizedBox(height: 12),
                _Card(title: 'Recharge history', child: Column(children: [
                  for (final r in _l(d['recharges'])) _row(usd(r['usd']), '+${fmt(asInt(r['coins']))} gold'),
                  if (_l(d['recharges']).isEmpty) const Text('Abhi koi recharge nahi', style: TextStyle(color: AppColors.muted)),
                ])),
              ]),
            ),
    );
  }

  Future<Map<String, String>?> _form(String title, List<(String key, String label, bool number)> fields, {Widget Function(Map<String, TextEditingController>)? preview}) {
    final ctrls = {for (final f in fields) f.$1: TextEditingController()};
    return showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 24),
        child: StatefulBuilder(
          builder: (c, setS) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: display(22)),
            const SizedBox(height: 14),
            for (final f in fields) ...[
              TextField(
                controller: ctrls[f.$1],
                keyboardType: f.$3 ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
                decoration: InputDecoration(hintText: f.$2),
                onChanged: (_) => setS(() {}),
              ),
              const SizedBox(height: 10),
            ],
            if (preview != null) preview(ctrls),
            const SizedBox(height: 8),
            FilledButton(onPressed: () => Navigator.pop(c, {for (final e in ctrls.entries) e.key: e.value.text.trim()}), child: const Text('Jari rakhein')),
          ]),
        ),
      ),
    );
  }

  Map<String, dynamic> _tier(List<Map<String, dynamic>> tiers, double v) =>
      tiers.lastWhere((t) => v >= _d(t['minUsd']), orElse: () => tiers.first);

  Future<void> _sellSheet(Map<String, dynamic> p) async {
    final range = _m(p['sellRange']);
    final r = await _form('Gold bechein', [('sid', 'Khareedar ki ID', true), ('usd', 'Kitne \$ mile', true), ('coins', 'Kitna gold dena hai', true)], preview: (c) {
      final u = double.tryParse(c['usd']!.text) ?? 0;
      final g = int.tryParse(c['coins']!.text) ?? 0;
      if (u <= 0 || g <= 0) return Text('Rate ${fmt(asInt(range['min']))}–${fmt(asInt(range['max']))} gold per \$1 hona chahiye', style: const TextStyle(color: AppColors.muted));
      final rate = (g / u).round();
      final low = rate < asInt(range['min']);
      final high = rate > asInt(range['max']);
      return Text(
        low ? 'Rate $rate kam hai: ${fmt(asInt(p['undersellFine']))} gold jurmana aur suspend' : high ? 'Rate $rate zyada hai: ye bikri nahi hogi' : 'Rate $rate theek hai',
        style: TextStyle(color: low || high ? AppColors.mehndi : AppColors.firozi, fontWeight: FontWeight.w700),
      );
    });
    if (r == null) return;
    final sid = int.tryParse(r['sid']!), u = double.tryParse(r['usd']!), g = int.tryParse(r['coins']!);
    if (sid == null || u == null || g == null) return;
    await _post('/reseller/sell', {'toSid': sid, 'usd': u, 'coins': g}, (x) => x['fined'] != null && asInt(x['fined']) > 0 ? 'Bik gaya, magar jurmana laga aur suspend' : 'Transfer ho gaya');
  }

  Future<void> _salarySheet(Map<String, dynamic> p) async {
    final tiers = _l(p['salaryTiers']);
    final basic = asInt(p['basicCoinsPerUsd']);
    final r = await _form('Agency ko salary dein', [('sid', 'Agency ki ID', true), ('usd', 'Salary (\$)', true)], preview: (c) {
      final u = double.tryParse(c['usd']!.text) ?? 0;
      if (u <= 0) return const SizedBox.shrink();
      final t = _tier(tiers, u);
      final coins = (u * basic).round() + (u * _d(t['bonusPerUsd'])).round();
      return Text('${fmt(coins)} gold + ${fmt(asInt(t['agentBeans']))} beans + SVIP${t['agentSvip']} agency ko · aap ko ${fmt(asInt(t['resellerBeans']))} beans', style: const TextStyle(color: AppColors.zari));
    });
    if (r == null) return;
    final sid = int.tryParse(r['sid']!), u = double.tryParse(r['usd']!);
    if (sid == null || u == null) return;
    await _post('/reseller/pay-salary', {'agencySid': sid, 'usd': u}, (x) => '${fmt(asInt(x['coins']))} gold salary di gayi');
  }

  Future<void> _rechargeSheet(Map<String, dynamic> p) async {
    final tiers = _l(p['rechargeTiers']);
    final basic = asInt(p['basicCoinsPerUsd']);
    final r = await _form('Recharge darj karein', [('sid', 'Reseller ki ID', true), ('usd', 'Raqam (\$)', true), ('ref', 'Transaction ID', false)], preview: (c) {
      final u = double.tryParse(c['usd']!.text) ?? 0;
      if (u <= 0) return const SizedBox.shrink();
      final t = _tier(tiers, u);
      final coins = (u * basic).round() + (u * _d(t['bonusPerUsd'])).round();
      return Text('${fmt(coins)} gold${asInt(t['beans']) > 0 ? ' + ${fmt(asInt(t['beans']))} beans' : ''}${t['svip'] != null ? ' + SVIP${t['svip']} 7 din' : ''}', style: const TextStyle(color: AppColors.zari));
    });
    if (r == null) return;
    final sid = int.tryParse(r['sid']!), u = double.tryParse(r['usd']!);
    if (sid == null || u == null || r['ref']!.length < 4) return;
    await _post('/reseller/recharge', {'sid': sid, 'usd': u, 'txRef': r['ref']}, (x) => '${fmt(asInt(x['coins']))} gold credit ho gaya');
  }

  Future<void> _grantSheet(Map<String, dynamic> p) async {
    final r = await _form('Reseller banayein', [('sid', 'User ID', true), ('type', 'private ya public', false), ('bond', 'Bond (\$), public ke liye ${p['publicBondUsd']}', true)]);
    if (r == null) return;
    final sid = int.tryParse(r['sid']!);
    final type = r['type']!.toLowerCase() == 'public' ? 'public' : 'private';
    if (sid == null) return;
    await _post('/reseller/grant', {'sid': sid, 'type': type, 'bondUsd': double.tryParse(r['bond']!) ?? 0}, (_) => 'Reseller ban gaya');
  }

  Future<void> _suspendSheet() async {
    final r = await _form('Suspend / bahal', [('sid', 'Reseller ki ID', true), ('on', 'suspend ya bahal', false)]);
    if (r == null) return;
    final sid = int.tryParse(r['sid']!);
    if (sid == null) return;
    final on = r['on']!.toLowerCase().startsWith('s');
    await _post('/reseller/suspend', {'sid': sid, 'suspended': on}, (_) => on ? 'Suspend kar diya' : 'Bahal kar diya');
  }
}

// ---------------------------------------------------------------------------
// Policy tables
// ---------------------------------------------------------------------------

class PolicyScreen extends StatelessWidget {
  const PolicyScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Policy'),
            bottom: const TabBar(isScrollable: true, indicatorColor: AppColors.zari, labelColor: AppColors.zari, unselectedLabelColor: AppColors.muted, tabs: [
              Tab(text: 'Host / Agent'), Tab(text: 'BD'), Tab(text: 'Super Admin'), Tab(text: 'Reseller'),
            ]),
          ),
          body: _Loader(
            path: '/earnings/policy',
            periods: const [],
            labels: const [],
            builder: (context, d, _) {
              final host = _m(d['host']);
              final bd = _m(d['bd']);
              final sa = _m(d['superAdmin']);
              final rs = _m(d['reseller']);
              return TabBarView(children: [
                _table(
                  'Haftawar. Har 10 gold par 3 diamond. Bonus ke liye target aur 5 din / 10 ghante mic dono zaroori.',
                  ['LV', 'Gold target', 'Host \$', 'Agent \$'],
                  [for (final l in _l(host['levels'])) ['${l['level']}', fmt(asInt(l['coinTarget'])), usd(l['hostSalary']), usd(l['agentSalary'])]],
                ),
                _table(
                  'Mahana. Commission ${(_d(_m(bd['commission'])['base']) * 100).round()}% + ${(_d(_m(bd['commission'])['event']) * 100).round()}% event. \$20 se kam wali agency shamil nahi.',
                  ['LV', 'Agency income', 'Fixed salary'],
                  [for (final l in _l(bd['levels'])) ['${l['level']}', usd(l['agencyIncome']), usd(l['fixedSalary'])]],
                ),
                _table(
                  'Mahana. Commission ${(_d(_m(sa['commission'])['base']) * 100).round()}% + ${(_d(_m(sa['commission'])['event']) * 100).round()}% event. Neeche recruit rewards bhi.',
                  ['LV', 'Income', 'Fixed', 'Recruit gold'],
                  [
                    for (var i = 0; i < _l(sa['levels']).length; i++)
                      [
                        '${_l(sa['levels'])[i]['level']}',
                        usd(_l(sa['levels'])[i]['agencyIncome']),
                        usd(_l(sa['levels'])[i]['fixedSalary']),
                        i < _l(sa['recruitRewards']).length ? fmt(asInt(_l(sa['recruitRewards'])[i]['coins'])) : '-',
                      ],
                  ],
                ),
                _table(
                  'Basic ${fmt(asInt(rs['basicCoinsPerUsd']))} gold/\$. Bechne ka rate ${fmt(asInt(_m(rs['sellRange'])['min']))}–${fmt(asInt(_m(rs['sellRange'])['max']))}. Kam rate par ${fmt(asInt(rs['undersellFine']))} jurmana. Public bond \$${rs['publicBondUsd']}.',
                  ['Recharge', 'Bonus/\$', 'Beans', 'SVIP'],
                  [for (final t in _l(rs['rechargeTiers'])) ['\$${t['minUsd']}+', fmt(asInt(t['bonusPerUsd'])), fmt(asInt(t['beans'])), t['svip'] == null ? '-' : 'SVIP${t['svip']}']],
                ),
              ]);
            },
          ),
        ),
      );

  Widget _table(String note, List<String> head, List<List<String>> rows) => ListView(padding: const EdgeInsets.all(16), children: [
        Text(note, style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            Container(
              color: AppColors.raised,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [for (final h in head) Expanded(child: Text(h, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.zari, fontSize: 12)))]),
            ),
            for (var i = 0; i < rows.length; i++)
              Container(
                color: i.isOdd ? AppColors.surface2 : null,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(children: [for (final c in rows[i]) Expanded(child: Text(c, style: const TextStyle(fontSize: 13)))]),
              ),
          ]),
        ),
      ]);
}
