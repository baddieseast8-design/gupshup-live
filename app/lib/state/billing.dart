import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../models.dart';
import 'session.dart';

/// Google Play / App Store billing for coin packs and bundles. One listener for
/// the whole app so no purchase is missed; the server verifies every token.
class Billing {
  Billing._();
  static final Billing instance = Billing._();

  final _iap = InAppPurchase.instance;
  final messenger = GlobalKey<ScaffoldMessengerState>();
  final Map<String, ProductDetails> products = {};
  bool available = false;
  Session? _session;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  void start(Session s) {
    _session = s;
    _sub ??= _iap.purchaseStream.listen(_onPurchases, onError: (Object _) => _say('Purchase failed'));
  }

  Future<void> load(Set<String> ids) async {
    try {
      available = await _iap.isAvailable();
      if (!available || ids.isEmpty) return;
      final q = await _iap.queryProductDetails(ids);
      for (final p in q.productDetails) {
        products[p.id] = p;
      }
    } catch (_) {
      available = false;
    }
  }

  /// Starts the Play Store purchase sheet. Returns an error to show, or null.
  Future<String?> buy(String productId) async {
    final pd = products[productId];
    if (pd == null) return available ? 'This item is not set up on Play Store yet' : 'Play Store is not available right now';
    await _iap.buyConsumable(purchaseParam: PurchaseParam(productDetails: pd));
    return null;
  }

  void _say(String msg) => messenger.currentState?.showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    final s = _session;
    for (final p in list) {
      if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
        if (s == null) continue;
        try {
          final res = await s.api.post('/wallet/purchase', {
            'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
            'productId': p.productID,
            'orderId': p.purchaseID ?? 'tok-${p.verificationData.serverVerificationData.hashCode}',
            'purchaseToken': p.verificationData.serverVerificationData,
          });
          s.setCoins(asInt(res['coins']));
          await s.refresh();
          _say(p.productID.startsWith('bundle_') ? 'Bundle received! Rewards added to your account' : 'Gold added');
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
        } catch (e) {
          // already credited before: finish it so Play doesn't refund
          if ('$e'.contains('already') && p.pendingCompletePurchase) await _iap.completePurchase(p);
          _say('$e');
        }
      } else if (p.status == PurchaseStatus.error) {
        _say(p.error?.message ?? 'Purchase not completed');
      }
    }
  }
}
