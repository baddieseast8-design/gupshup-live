import 'earnings_screen.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'admin_screen.dart';
import 'svip_screen.dart';

class MeScreen extends StatelessWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final me = s.me;
    if (me == null) return const SizedBox();
    final c = s.counts;
    return Scaffold(
      backgroundColor: AppColors.meBg,
      body: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(padding: EdgeInsets.zero, children: [
          Container(
            color: const Color(0xFF3A1238),
            padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 16, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                FramedAvatar(user: me, size: 76),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(me.name, style: display(24, color: me.svipLevel > 0 ? nameColor(me) : AppColors.zari)),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: '${me.sid}'));
                        toast(context, 'SID copy ho gaya');
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text('SID ${me.sid}  ⧉', style: const TextStyle(color: Color(0xFFF5D0C5), fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ]),
                ),
                IconButton(tooltip: 'Profile edit', icon: const Icon(Icons.edit), onPressed: () => _editName(context, s)),
              ]),
              const SizedBox(height: 10),
              UserBadges(user: me),
              const SizedBox(height: 14),
              Row(children: [
                _count('Follow', c['follow']),
                _count('Fans', c['fans']),
                _count('Friends', c['friends']),
                _count('Visitors', c['visitors'], extra: asInt(c['newVisitors'])),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SvipScreen())),
                child: Container(
                  height: 70,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(colors: [Color(0xFF8E1C2E), Color(0xFFD3203A), Color(0xFF8E1C2E)]),
                    border: Border.all(color: AppColors.zari, width: 1.5),
                  ),
                  child: Text(me.svipLevel > 0 ? 'SVIP${me.svipLevel} active hai' : 'SVIP aur Queen dekhein', style: display(22, color: const Color(0xFFFFE58A))),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _wallet(context, 'Coins', me.coins, const Color(0xFFB7791F))),
                const SizedBox(width: 10),
                Expanded(child: _wallet(context, 'Diamonds', me.diamonds, const Color(0xFF2563EB))),
              ]),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
                child: Column(children: [
                  _item(context, Icons.account_balance_wallet, 'Kamai center', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EarningsScreen()))),
                  if (me.isStaff) _item(context, Icons.admin_panel_settings, _staffTitle(me.role), () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen()))),
                  _item(context, Icons.receipt_long, 'Wallet history', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen()))),
                  _item(context, Icons.visibility, 'Visitors', () => s.api.post('/users/me/visitors/seen').then((_) => s.refresh())),
                  _item(context, Icons.help_outline, 'Feedback aur Help', () => toast(context, 'Support: [SUPPORT EMAIL]')),
                  _item(context, Icons.logout, 'Logout', s.logout),
                ]),
              ),
              const SizedBox(height: 90),
            ]),
          ),
        ]),
      ),
    );
  }

  String _staffTitle(String role) => role == 'superadmin' ? 'Super Admin Center' : role == 'bd' ? 'BD Center' : 'Agency Center';

  Future<void> _editName(BuildContext context, Session s) async {
    final t = TextEditingController(text: s.me?.name);
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Naam'),
        content: TextField(controller: t, maxLength: 30),
        actions: [FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('Save'))],
      ),
    );
    if (v == null || v.isEmpty) return;
    try {
      await s.api.patch('/users/me', {'name': v});
      await s.refresh();
    } catch (e) {
      if (context.mounted) toast(context, e.toString());
    }
  }

  Widget _count(String label, dynamic v, {int extra = 0}) => Expanded(
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${v ?? 0}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            if (extra > 0) Padding(padding: const EdgeInsets.only(left: 3), child: Pill('+$extra', color: AppColors.danger, fontSize: 10)),
          ]),
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFFF5D0C5))),
        ]),
      );

  Widget _wallet(BuildContext context, String label, int value, Color color) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Align(alignment: Alignment.centerLeft, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
          Text(fmt(value), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFFFFF3C4))),
          const SizedBox(height: 6),
          FilledButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen())),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFDE68A), foregroundColor: const Color(0xFF5A3A00), minimumSize: const Size(40, 34)),
            child: const Text('Recharge', style: TextStyle(fontSize: 13)),
          ),
        ]),
      );

  Widget _item(BuildContext context, IconData icon, String label, VoidCallback onTap) => ListTile(
        leading: Icon(icon, color: const Color(0xFFF0ABFC)),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}

/// Coin packs through Google Play / App Store, plus wallet history.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  List<Map<String, dynamic>> _packs = [];
  List<Map<String, dynamic>> _txns = [];
  Map<String, ProductDetails> _products = {};
  bool _storeOk = false;

  @override
  void initState() {
    super.initState();
    _sub = _iap.purchaseStream.listen(_onPurchases, onError: (Object e) => toast(context, 'Purchase error'));
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final res = await context.read<Session>().api.get('/wallet');
    _packs = (res['packs'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _txns = (res['txns'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _storeOk = await _iap.isAvailable();
    if (_storeOk) {
      final q = await _iap.queryProductDetails(_packs.map((p) => p['productId'] as String).toSet());
      _products = {for (final p in q.productDetails) p.id: p};
    }
    if (mounted) setState(() {});
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    final s = context.read<Session>();
    for (final p in list) {
      if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
        try {
          final res = await s.api.post('/wallet/purchase', {
            'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
            'productId': p.productID,
            'orderId': p.purchaseID ?? p.verificationData.serverVerificationData.hashCode.toString(),
            'purchaseToken': p.verificationData.serverVerificationData,
          });
          s.setCoins(asInt(res['coins']));
          if (mounted) toast(context, 'Coins add ho gaye');
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
        } catch (e) {
          if (mounted) toast(context, e.toString());
        }
      } else if (p.status == PurchaseStatus.error) {
        if (mounted) toast(context, p.error?.message ?? 'Purchase nahi hui');
      }
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Coins: ${fmt(me?.coins ?? 0)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.gold)),
        const SizedBox(height: 12),
        if (!_storeOk) const Text('Store abhi available nahi (emulator ya store setup baqi).', style: TextStyle(color: AppColors.muted)),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.2,
          children: [
            for (final p in _packs)
              InkWell(
                onTap: () {
                  final pd = _products[p['productId']];
                  if (pd == null) {
                    toast(context, 'Ye pack store mein set nahi');
                    return;
                  }
                  _iap.buyConsumable(purchaseParam: PurchaseParam(productDetails: pd));
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('${fmt(asInt(p['coins']))} coins', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.gold)),
                    Text(_products[p['productId']]?.price ?? '-', style: const TextStyle(color: AppColors.muted)),
                  ]),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        const Text('History', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        for (final t in _txns)
          ListTile(
            dense: true,
            title: Text('${t['type']} · ${t['currency']}'),
            subtitle: Text((t['ref'] ?? '') as String),
            trailing: Text('${asInt(t['amount']) > 0 ? '+' : ''}${fmt(asInt(t['amount']))}', style: TextStyle(color: asInt(t['amount']) > 0 ? AppColors.teal : AppColors.coral, fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }
}
