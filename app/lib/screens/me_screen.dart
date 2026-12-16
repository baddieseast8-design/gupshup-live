import 'earnings_screen.dart';
import '../widgets/art.dart';
import '../state/billing.dart';
import 'store_screen.dart';
import 'offers.dart';
import 'tasks_screen.dart';
import 'family_screen.dart';
import 'moments_screen.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:image_picker/image_picker.dart';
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
import '../widgets/decor.dart';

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
                GestureDetector(onTap: () => _editProfile(context, s), child: FramedAvatar(user: me, size: 76)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(me.name, style: display(24, color: me.svipLevel > 0 ? nameColor(me) : AppColors.zari)),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: '${me.sid}'));
                        toast(context, 'SID copied');
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text('SID ${me.sid}  ⧉', style: const TextStyle(color: Color(0xFFF5D0C5), fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ]),
                ),
                IconButton(tooltip: 'Profile edit', icon: const Icon(Icons.edit), onPressed: () => _editProfile(context, s)),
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
                  child: Text(me.svipLevel > 0 ? 'SVIP${me.svipLevel} is active' : 'See SVIP and Queen', style: display(22, color: const Color(0xFFFFE58A))),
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
                  _item(context, Icons.redeem, 'Daily rewards: check-in and tasks', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TasksScreen()))),
                  _item(context, Icons.shield, 'Family', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FamilyScreen()))),
                  _item(context, Icons.photo_library, 'My moments', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MomentsScreen(sid: me.sid, title: 'My moments')))),
                  _item(context, Icons.local_offer, 'Bundles and offers', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BundlesScreen()))),
                  _item(context, Icons.storefront, 'Store: frames and rides', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StoreScreen()))),
                  _item(context, Icons.account_balance_wallet, 'Earnings center', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EarningsScreen()))),
                  if (me.isStaff) _item(context, Icons.admin_panel_settings, _staffTitle(me.role), () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen()))),
                  _item(context, Icons.receipt_long, 'Wallet history', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen()))),
                  _item(context, Icons.visibility, 'Visitors', () => s.api.post('/users/me/visitors/seen').then((_) => s.refresh())),
                  _item(context, Icons.help_outline, 'Feedback and help', () => toast(context, 'Support: [SUPPORT EMAIL]')),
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

  String _staffTitle(String role) => role == 'superadmin' ? 'Super Admin Center' : role == 'manager' ? 'Manager Center' : role == 'bd' ? 'BD Center' : 'Agency Center';

  Future<void> _editProfile(BuildContext context, Session s) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.gif_box, color: AppColors.zari),
            title: const Text('Change profile photo', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text((s.me?.svipLevel ?? 0) >= gifAvatarSvip ? 'JPG, PNG or animated GIF, up to 2 MB' : 'JPG or PNG. Animated GIF is for SVIP$gifAvatarSvip and above'),
            onTap: () => Navigator.pop(c, 'photo'),
          ),
          if (s.me?.avatar != null)
            ListTile(leading: const Icon(Icons.hide_image), title: const Text('Remove photo'), onTap: () => Navigator.pop(c, 'remove')),
          ListTile(leading: const Icon(Icons.badge), title: const Text('Change name'), onTap: () => Navigator.pop(c, 'name')),
        ]),
      ),
    );
    if (!context.mounted || pick == null) return;
    if (pick == 'name') return _editName(context, s);
    try {
      if (pick == 'remove') {
        await s.api.delete('/users/me/avatar');
      } else {
        final ok = await _uploadAvatar(context, s);
        if (!ok) return;
      }
      await s.refresh();
      if (context.mounted) toast(context, pick == 'remove' ? 'Photo removed' : 'New photo set');
    } catch (e) {
      if (context.mounted) toast(context, e.toString());
    }
  }

  /// Picks a picture without re-encoding it, so an animated GIF stays animated
  /// (SVIP6+ only). Still photos, and GIFs from everyone else, go up as a
  /// 512 px PNG of the first frame.
  Future<bool> _uploadAvatar(BuildContext context, Session s) async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (f == null) return false;
    final bytes = await f.readAsBytes();
    final mime = _imageMime(bytes);
    final animated = mime == 'image/gif' || mime == 'image/webp';
    final svip = s.me?.svipLevel ?? 0;
    if (animated && svip >= gifAvatarSvip) {
      if (bytes.length > 2 * 1024 * 1024) {
        if (context.mounted) toast(context, 'GIF must be under 2 MB');
        return false;
      }
      final still = await _stillPng(bytes);
      if (still == null) return false;
      if (context.mounted) toast(context, 'Uploading photo...');
      await s.api.post('/users/me/avatar', {
        'image': 'data:$mime;base64,${base64Encode(bytes)}',
        'still': 'data:image/png;base64,${base64Encode(still)}',
      });
      return true;
    }
    if (animated && context.mounted) {
      final choice = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Animated photo'),
          content: Text('Animated GIF photos are an SVIP$gifAvatarSvip+ privilege. You can use the first frame as a still photo.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, 'svip'), child: Text('Get SVIP$gifAvatarSvip')),
            FilledButton(onPressed: () => Navigator.pop(c, 'still'), child: const Text('Use still photo')),
          ],
        ),
      );
      if (choice == 'svip' && context.mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SvipScreen()));
        return false;
      }
      if (choice != 'still') return false;
    }
    final png = await _stillPng(bytes);
    if (png == null) return false;
    if (context.mounted) toast(context, 'Uploading photo...');
    await s.api.post('/users/me/avatar', {'image': 'data:image/png;base64,${base64Encode(png)}'});
    return true;
  }

  /// First frame, at most 512 px wide, as PNG bytes.
  Future<Uint8List?> _stillPng(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 512);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  String _imageMime(Uint8List b) {
    if (b.length > 4 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'image/gif';
    if (b.length > 12 && String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' && String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') return 'image/webp';
    if (b.length > 3 && b[0] == 0x89 && b[1] == 0x50) return 'image/png';
    return 'image/jpeg';
  }

  Future<void> _editName(BuildContext context, Session s) async {
    final t = TextEditingController(text: s.me?.name);
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Name'),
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

const _txnLabels = <String, String>{
  'recharge': 'Recharge', 'gift_send': 'Gift sent', 'gift_receive': 'Gift received', 'svip': 'SVIP', 'transfer': 'Transfer',
  'reward': 'Reward', 'lucky_win': 'Lucky gift win', 'welcome': 'Welcome gift', 'store': 'Store', 'bag_send': 'Lucky bag dropped',
  'bag_grab': 'Lucky bag grabbed', 'bag_refund': 'Lucky bag refund', 'owner_adjust': 'Adjusted by the team', 'checkin': 'Daily check-in', 'task': 'Task reward',
};

/// Coin packs through Google Play / App Store, plus wallet history.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final _billing = Billing.instance;
  List<Map<String, dynamic>> _packs = [];
  List<Map<String, dynamic>> _txns = [];
  Map<String, ProductDetails> get _products => _billing.products;
  bool get _storeOk => _billing.available;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await context.read<Session>().api.get('/wallet');
    _packs = (res['packs'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _txns = (res['txns'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    await _billing.load(_packs.map((p) => p['productId'] as String).toSet());
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.asset('assets/brand/poster_recharge.webp', fit: BoxFit.cover)),
        const SizedBox(height: 14),
        Row(children: [
          const CoinIcon(size: 30),
          const SizedBox(width: 8),
          Text(fmt(me?.coins ?? 0), style: display(28, color: AppColors.gold)),
          const SizedBox(width: 6),
          const Text('gold', style: TextStyle(color: AppColors.muted)),
        ]),
        const SizedBox(height: 12),
        if (!_storeOk) const Text('Store not available yet (emulator, or store setup pending).', style: TextStyle(color: AppColors.muted)),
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
                onTap: () async {
                  final err = await _billing.buy(p['productId'] as String);
                  if (err != null && context.mounted) toast(context, err);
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
            title: Text('${_txnLabels[t['type']] ?? t['type']} · ${t['currency']}'),
            subtitle: Text((t['ref'] ?? '') as String),
            trailing: Text('${asInt(t['amount']) > 0 ? '+' : ''}${fmt(asInt(t['amount']))}', style: TextStyle(color: asInt(t['amount']) > 0 ? AppColors.teal : AppColors.coral, fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }
}
