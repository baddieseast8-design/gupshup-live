import 'dart:async';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models.dart';
import 'session.dart';

/// A visual moment in the room: a gift being sent or a VIP walking in.
class RoomFx {
  RoomFx.gift({required this.from, required this.to, required this.giftId, required this.giftName, required this.price, required this.qty})
      : kind = 'gift';
  RoomFx.entry(this.from)
      : kind = 'entry',
        to = null,
        giftId = '',
        giftName = '',
        price = 0,
        qty = 0;
  final String kind;
  final AppUser from;
  final AppUser? to;
  final String giftId;
  final String giftName;
  final int price;
  final int qty;
  /// crown (299) and up get the full-screen photo celebration
  bool get big => price >= 299;
}

/// State of the voice room the user is currently in.
class RoomController extends ChangeNotifier {
  RoomController(this.session);
  final Session session;

  int? rid;
  int? roomId;
  Map<String, dynamic> room = {};
  Map<String, dynamic> stats = {};
  Map<String, dynamic> meFlags = {};
  List<Seat> seats = [];
  final List<RoomLine> lines = [];
  int online = 0;
  String? victory;
  String? giftBanner;
  String? error;
  bool loading = false;
  bool micOn = false;
  final Set<int> speaking = {};
  final StreamController<RoomFx> fx = StreamController<RoomFx>.broadcast();
  /// userId -> (emoji, nonce) for stickers currently showing over a seat
  final Map<int, (String, int)> stickers = {};
  int _stickerNonce = 0;

  RtcEngine? _engine;
  bool _broadcaster = false;
  final List<void Function()> _unsubs = [];
  Timer? _bannerTimer;

  /// PK battle state from the server (running, endsMs, red, blue, winner, topRed, topBlue)
  Map<String, dynamic>? pk;
  /// last finished PK, shown as a result banner for a few seconds
  Map<String, dynamic>? pkResult;
  Timer? _pkResultTimer;
  bool get pkRunning => pk != null && pk!['running'] == true;

  /// seats 1-7 play for red, 8-14 for blue; seat 0 (host) is neutral
  static String? teamOfSeat(int no) => no >= 1 && no <= 7 ? 'red' : no >= 8 && no <= 14 ? 'blue' : null;

  bool get isAdmin => meFlags['isAdmin'] == true;
  bool get isOwner => meFlags['isOwner'] == true;
  Seat? get mySeat {
    final id = session.me?.id;
    for (final s in seats) {
      if (s.user?.id == id) return s;
    }
    return null;
  }

  void _add(RoomLine l) {
    lines.add(l);
    if (lines.length > 200) lines.removeAt(0);
  }

  Future<void> open(int roomRid, {String? password}) async {
    if (rid == roomRid && roomId != null) return;
    await close();
    rid = roomRid;
    loading = true;
    error = null;
    notifyListeners();
    try {
      await _loadInfo();
      await _enter(password);
      _listen();
      try {
        final p = await session.api.get('/rooms/$rid/pk');
        pk = p['pk'] == null ? null : Map<String, dynamic>.from(p['pk'] as Map);
      } catch (_) {}
      _add(RoomLine('system', 'Sab ka swagat hai! Izzat se baat karein. Gandi baatein, tashaddud aur scam mana hai.'));
      final ann = (room['announcement'] ?? '') as String;
      if (ann.isNotEmpty) _add(RoomLine('announcement', ann));
      await _startVoice();
    } catch (e) {
      error = e.toString();
      rid = null;
      roomId = null;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> _loadInfo() async {
    final res = await session.api.get('/rooms/$rid');
    room = Map<String, dynamic>.from(res['room'] as Map);
    stats = Map<String, dynamic>.from(res['stats'] as Map);
    meFlags = Map<String, dynamic>.from(res['me'] as Map);
    seats = (res['seats'] as List).map((e) => Seat.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    online = asInt(room['online']);
  }

  Future<void> refreshInfo() async {
    if (rid == null) return;
    await _loadInfo();
    notifyListeners();
  }

  Future<void> _enter(String? password) async {
    final e = await session.api.post('/rooms/$rid/enter', password == null ? {} : {'password': password});
    roomId = asInt(e['roomId']);
    final ack = await session.rt.request('room:join', {'ticket': e['ticket']});
    if (ack['ok'] != true) throw Exception(ack['error'] ?? 'Room join nahi ho saka');
    online = asInt(ack['online']);
    _setSeats(ack['seats']);
  }

  void _setSeats(dynamic raw) {
    if (raw is! List) return;
    seats = raw.map((e) => Seat.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    _syncRole();
  }

  void _listen() {
    final rt = session.rt;
    _unsubs.addAll([
      rt.on('seats', (d) {
        _setSeats((d as Map)['seats']);
        notifyListeners();
      }),
      rt.on('room:online', (d) {
        online = asInt((d as Map)['online']);
        notifyListeners();
      }),
      rt.on('room:enter', (d) {
        final u = AppUser.fromJson(Map<String, dynamic>.from((d as Map)['user'] as Map));
        _add(RoomLine('enter', 'room mein aa gaye', user: u));
        if (u.svipLevel > 0 || u.queen || u.ride != null) fx.add(RoomFx.entry(u));
        notifyListeners();
      }),
      rt.on('chat', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        _add(RoomLine('chat', m['text'] as String, user: AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map))));
        notifyListeners();
      }),
      rt.on('sticker', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        final u = AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map));
        final emoji = '${m['emoji']}';
        final n = ++_stickerNonce;
        stickers[u.id] = (emoji, n);
        if (!seats.any((s) => s.user?.id == u.id)) _add(RoomLine('sticker', emoji, user: u));
        Timer(const Duration(milliseconds: 2800), () {
          if (stickers[u.id]?.$2 == n) {
            stickers.remove(u.id);
            notifyListeners();
          }
        });
        notifyListeners();
      }),
      rt.on('pk:update', (d) {
        pk = Map<String, dynamic>.from(d as Map);
        notifyListeners();
      }),
      rt.on('pk:end', (d) {
        pk = Map<String, dynamic>.from(d as Map);
        pkResult = pk;
        final w = pk!['winner'];
        _add(RoomLine('system', w == 'draw' ? 'PK barabar raha!' : 'PK khatam: ${w == 'red' ? 'Laal' : 'Neela'} team jeet gayi!'));
        _pkResultTimer?.cancel();
        _pkResultTimer = Timer(const Duration(seconds: 8), () {
          pkResult = null;
          notifyListeners();
        });
        notifyListeners();
      }),
      rt.on('dice', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        _add(RoomLine('dice', 'ne dice phenka: ${m['value']}', user: AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map))));
        notifyListeners();
      }),
      rt.on('gift', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        final from = AppUser.fromJson(Map<String, dynamic>.from(m['from'] as Map));
        final to = AppUser.fromJson(Map<String, dynamic>.from(m['to'] as Map));
        final gift = Map<String, dynamic>.from(m['gift'] as Map);
        _add(RoomLine('gift', 'ne ${to.name} ko ${gift['name']} x${m['qty']} bheja', user: from));
        fx.add(RoomFx.gift(from: from, to: to, giftId: gift['id'] as String, giftName: gift['name'] as String, price: asInt(gift['price']), qty: asInt(m['qty'])));
        notifyListeners();
      }),
      rt.on('lucky:victory', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        final u = AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map));
        _flash(victory: '${u.name} ne ${m['win']} coins jeetay');
        notifyListeners();
      }),
      rt.on('room:update', (d) {
        room.addAll(Map<String, dynamic>.from(d as Map));
        notifyListeners();
      }),
      rt.on('room:kicked', (d) {
        error = (d as Map)['reason'] as String? ?? 'Room se nikal diya gaya';
        close();
      }),
      rt.onReconnect(() async {
        if (rid != null) {
          try {
            await _enter(null);
            notifyListeners();
          } catch (_) {}
        }
      }),
    ]);
  }

  void _flash({String? gift, String? victory}) {
    if (gift != null) giftBanner = gift;
    if (victory != null) this.victory = victory;
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(seconds: 4), () {
      giftBanner = null;
      this.victory = null;
      notifyListeners();
    });
  }

  // ---------- voice (Agora)
  Future<void> _startVoice() async {
    final t = await session.api.get('/rooms/$rid/rtc-token');
    final appId = (t['appId'] ?? '') as String;
    if (appId.isEmpty) {
      _add(RoomLine('system', 'Voice band hai: server par AGORA_APP_ID set nahi'));
      return;
    }
    final engine = createAgoraRtcEngine();
    await engine.initialize(RtcEngineContext(appId: appId, channelProfile: ChannelProfileType.channelProfileLiveBroadcasting));
    engine.registerEventHandler(RtcEngineEventHandler(
      onAudioVolumeIndication: (connection, speakers, speakerNumber, totalVolume) {
        final now = <int>{};
        for (final s in speakers) {
          if ((s.volume ?? 0) > 20) now.add(s.uid == 0 ? (session.me?.id ?? 0) : (s.uid ?? 0));
        }
        if (!setEquals(now, speaking)) {
          speaking
            ..clear()
            ..addAll(now);
          notifyListeners();
        }
      },
      onError: (err, msg) => debugPrint('agora error $err $msg'),
    ));
    await engine.enableAudio();
    await engine.setAudioProfile(profile: AudioProfileType.audioProfileMusicStandard, scenario: AudioScenarioType.audioScenarioChatroom);
    await engine.enableAudioVolumeIndication(interval: 400, smooth: 3, reportVad: true);
    await engine.joinChannel(
      token: (t['token'] as String?) ?? '',
      channelId: t['channel'] as String,
      uid: asInt(t['uid']),
      options: const ChannelMediaOptions(
        clientRoleType: ClientRoleType.clientRoleAudience,
        publishMicrophoneTrack: false,
        autoSubscribeAudio: true,
      ),
    );
    _engine = engine;
    _broadcaster = false;
    await _syncRole();
  }

  /// Become a speaker when I sit on a seat; go back to listener when I leave it.
  Future<void> _syncRole() async {
    final engine = _engine;
    if (engine == null) return;
    final seat = mySeat;
    final shouldSpeak = seat != null;
    if (shouldSpeak && !_broadcaster) {
      final perm = await Permission.microphone.request();
      if (!perm.isGranted) {
        error = 'Mic ki ijazat chahiye';
        notifyListeners();
        return;
      }
      _broadcaster = true;
      micOn = true;
      await engine.updateChannelMediaOptions(const ChannelMediaOptions(clientRoleType: ClientRoleType.clientRoleBroadcaster, publishMicrophoneTrack: true));
    } else if (!shouldSpeak && _broadcaster) {
      _broadcaster = false;
      micOn = false;
      await engine.updateChannelMediaOptions(const ChannelMediaOptions(clientRoleType: ClientRoleType.clientRoleAudience, publishMicrophoneTrack: false));
    }
    if (_broadcaster) {
      final mutedByAdmin = seat?.muted ?? false;
      await engine.muteLocalAudioStream(!micOn || mutedByAdmin);
    }
  }

  // ---------- actions
  Future<String?> seatAction(int no, String action, {int? sid}) async {
    try {
      final res = await session.api.post('/rooms/$rid/seats/$no/$action', sid == null ? {} : {'sid': sid});
      _setSeats(res['seats']);
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> toggleMic() async {
    if (mySeat == null) return;
    micOn = !micOn;
    await _engine?.muteLocalAudioStream(!micOn);
    notifyListeners();
  }

  Future<String?> sendChat(String text) async {
    final res = await session.rt.request('room:chat', {'roomId': roomId, 'text': text});
    return res['ok'] == true ? null : (res['error'] as String? ?? 'Message nahi gaya');
  }

  Future<String?> startPk(int minutes) async {
    try {
      final r = await session.api.post('/rooms/$rid/pk', {'minutes': minutes});
      pk = Map<String, dynamic>.from(r['pk'] as Map);
      pkResult = null;
      notifyListeners();
      return null;
    } catch (e) {
      return '$e';
    }
  }

  Future<String?> stopPk() async {
    try {
      await session.api.post('/rooms/$rid/pk/stop');
      return null;
    } catch (e) {
      return '$e';
    }
  }

  Future<String?> sendSticker(String pack, int index) async {
    final res = await session.rt.request('room:sticker', {'roomId': roomId, 'pack': pack, 'index': index});
    return res['ok'] == true ? null : (res['error'] as String? ?? 'Sticker nahi gaya');
  }

  Future<String?> rollDice() async {
    final res = await session.rt.request('room:dice', {'roomId': roomId});
    return res['ok'] == true ? null : (res['error'] as String? ?? 'Dice band hai');
  }

  Future<void> close() async {
    for (final u in _unsubs) {
      u();
    }
    _unsubs.clear();
    _bannerTimer?.cancel();
    _pkResultTimer?.cancel();
    pk = null;
    pkResult = null;
    if (roomId != null) {
      await session.rt.request('room:leave', {'roomId': roomId});
    }
    final engine = _engine;
    _engine = null;
    if (engine != null) {
      await engine.leaveChannel();
      await engine.release();
    }
    rid = null;
    roomId = null;
    seats = [];
    lines.clear();
    speaking.clear();
    micOn = false;
    _broadcaster = false;
    notifyListeners();
  }
}
