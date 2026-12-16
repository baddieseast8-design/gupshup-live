import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api.dart';
import '../api/realtime.dart';
import '../config.dart';
import '../models.dart';

/// Logged-in user, token and shared API/socket clients.
class Session extends ChangeNotifier {
  final Api api = Api();
  final Realtime rt = Realtime();
  AppUser? me;
  Map<String, dynamic> counts = {};
  Map<String, dynamic>? myRoom;
  int unread = 0;
  bool ready = false;

  Session() {
    api.onUnauthorized = logout;
    rt.on('dm', (_) {
      unread++;
      notifyListeners();
    });
    rt.on('profile:update', (_) => refresh());
  }

  bool get loggedIn => api.token != null && me != null;

  Future<void> restore() async {
    await loadApiUrl();
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString('token');
    if (t != null) {
      api.token = t;
      try {
        await refresh();
        rt.connect(t);
      } catch (_) {
        api.token = null;
      }
    }
    ready = true;
    notifyListeners();
  }

  Future<void> _saveLogin(Map<String, dynamic> res) async {
    final t = res['token'] as String;
    api.token = t;
    (await SharedPreferences.getInstance()).setString('token', t);
    me = AppUser.fromJson(res['user'] as Map<String, dynamic>);
    rt.connect(t);
    await refresh();
  }

  Future<bool> sendOtp(String phone) async {
    final res = await api.post('/auth/otp/send', {'phone': phone});
    return res['devMode'] == true;
  }

  Future<void> verifyOtp(String phone, String code) async {
    await _saveLogin(await api.post('/auth/otp/verify', {'phone': phone, 'code': code}));
  }

  Future<void> guestLogin() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('deviceId');
    if (id == null) {
      final r = Random.secure();
      id = List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
      await prefs.setString('deviceId', id);
    }
    await _saveLogin(await api.post('/auth/guest', {'deviceId': id}));
  }

  Future<void> refresh() async {
    final res = await api.get('/users/me');
    me = AppUser.fromJson(res['user'] as Map<String, dynamic>);
    counts = Map<String, dynamic>.from(res['counts'] as Map);
    myRoom = res['myRoom'] == null ? null : Map<String, dynamic>.from(res['myRoom'] as Map);
    try {
      final m = await api.get('/messages');
      unread = asInt(m['unreadTotal']);
    } catch (_) {}
    notifyListeners();
  }

  void setUnread(int n) {
    unread = n;
    notifyListeners();
  }

  void setCoins(int coins) {
    final u = me;
    if (u == null) return;
    me = AppUser(id: u.id, sid: u.sid, name: u.name, avatar: u.avatar, country: u.country, role: u.role, wealthLevel: u.wealthLevel, charmLevel: u.charmLevel, svipLevel: u.svipLevel, svipUntil: u.svipUntil, queen: u.queen, coins: coins, diamonds: u.diamonds, beans: u.beans, resellerType: u.resellerType, resellerSuspended: u.resellerSuspended, frame: u.frame, ride: u.ride, familyBadge: u.familyBadge, familyRole: u.familyRole, roleFrame: u.roleFrame, prettyId: u.prettyId, prettyStyle: u.prettyStyle);
    notifyListeners();
  }

  Future<void> logout() async {
    api.token = null;
    me = null;
    rt.disconnect();
    (await SharedPreferences.getInstance()).remove('token');
    notifyListeners();
  }
}
