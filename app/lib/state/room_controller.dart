import 'dart:async';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:file_picker/file_picker.dart';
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
  /// my mic, mirrored from my seat on the server so everyone sees the same thing
  bool micOn = false;
  /// hear the room or not (only on this phone)
  bool speakerOn = true;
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

  /// lucky bags waiting to be grabbed in this room
  final List<LuckyBag> bags = [];
  List<int> bagCoins = const [1000, 5000, 10000, 50000, 100000];
  List<int> bagParts = const [5, 10, 20, 50];

  /// The seats split in half for PK: 15 seats -> 1-7 red, 8-14 blue; 10 -> 1-5, 6-10.
  static String? teamOfSeat(int no, [int count = 15]) {
    final half = count ~/ 2;
    return no >= 1 && no <= half ? 'red' : no > half && no <= half * 2 ? 'blue' : null;
  }

  /// 5, 10 or 15 seats, chosen by the owner
  int get seatCount => asInt(room['seatCount']) == 0 ? 15 : asInt(room['seatCount']);
  List<Seat> get visibleSeats => seats.where((s) => s.no <= seatCount).toList();
  /// 'free' = anyone takes a seat; 'approval' = ask first, an admin lets you in
  bool get micApproval => room['micMode'] == 'approval';

  /// people waiting for the mic (admins see this)
  List<AppUser> micQueue = [];
  bool micRequested = false;
  /// an invite to the mic waiting for my answer
  Map<String, dynamic>? micInvite;
  final StreamController<Map<String, dynamic>> invites = StreamController<Map<String, dynamic>>.broadcast();

  /// seat calculator: sid -> coins received while it is on
  bool calcOn = false;
  Map<int, int> calcScores = {};

  /// seat no -> (emoji id, nonce) for a reaction popping over the seat
  final Map<int, (String, int)> reactions = {};
  int _reactNonce = 0;

  /// Truth or Dare round on screen
  Map<String, dynamic>? tod;
  int todNonce = 0;
  Timer? _todTimer;

  /// music: what is on in the room, and my own player when I play
  String? nowPlaying;
  AppUser? nowPlayingBy;
  String? myTrack;
  bool myTrackPaused = false;
  int musicVolume = 60;

  bool get isAdmin => meFlags['isAdmin'] == true;
  bool get isOwner => meFlags['isOwner'] == true;
  bool get isSupervisor => meFlags['isSupervisor'] == true;
  /// owner 3, supervisor 2, admin 1, everyone else 0
  static int rankOf(String? role) => switch (role) { 'owner' => 3, 'supervisor' => 2, 'admin' => 1, _ => 0 };
  int get myRank => isOwner ? 3 : isSupervisor ? 2 : isAdmin ? 1 : 0;
  /// can I moderate this person? (the server checks too)
  bool canModerate(AppUser u) => u.id != session.me?.id && myRank > rankOf(u.roomRole);
  /// end of my chat mute in this room (ms), 0 = free to chat
  int silencedUntil = 0;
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
      await _loadBags();
      if (isAdmin) await _loadQueue();
      _add(RoomLine('system', 'Welcome everyone! Be respectful. Abuse, violence and scams are not allowed.'));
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
    _setCalc(room['calc']);
  }

  void _setCalc(dynamic raw) {
    if (raw is! Map) return;
    calcOn = raw['on'] == true;
    final sc = raw['scores'];
    calcScores = sc is Map ? sc.map((k, v) => MapEntry(int.tryParse('$k') ?? 0, asInt(v))) : {};
  }

  int calcFor(AppUser? u) => u == null ? 0 : (calcScores[u.sid] ?? 0);

  Future<void> refreshInfo() async {
    if (rid == null) return;
    await _loadInfo();
    notifyListeners();
  }

  Future<void> _enter(String? password) async {
    final e = await session.api.post('/rooms/$rid/enter', password == null ? {} : {'password': password});
    roomId = asInt(e['roomId']);
    var ack = await session.rt.request('room:join', {'ticket': e['ticket']});
    if (ack['ok'] != true) {
      // a stale connection (old login, or lost in the background): connect again and retry once
      await session.rt.reconnect();
      final e2 = await session.api.post('/rooms/$rid/enter', password == null ? {} : {'password': password});
      roomId = asInt(e2['roomId']);
      ack = await session.rt.request('room:join', {'ticket': e2['ticket']});
    }
    if (ack['ok'] != true) throw Exception(ack['error'] ?? 'Could not join the room');
    online = asInt(ack['online']);
    _setSeats(ack['seats']);
  }

  Future<void> _loadBags() async {
    try {
      final b = await session.api.get('/rooms/$rid/bags');
      bags
        ..clear()
        ..addAll((b['bags'] as List).map((e) => LuckyBag.fromJson(Map<String, dynamic>.from(e as Map))));
      bagCoins = (b['coins'] as List).map(asInt).toList();
      bagParts = (b['parts'] as List).map(asInt).toList();
    } catch (_) {}
  }

  /// Drop a lucky bag. Returns an error text, or null when it worked.
  Future<String?> dropBag(int coins, int parts) async {
    try {
      final r = await session.api.post('/rooms/$rid/bags', {'coins': coins, 'parts': parts});
      session.setCoins(asInt(r['coins']));
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// Grab a share of a lucky bag. Returns (coins won, error).
  Future<(int, String?)> grabBag(LuckyBag b) async {
    try {
      final r = await session.api.post('/rooms/$rid/bags/${b.id}/grab');
      b.grabbed = true;
      session.setCoins(asInt(r['balance']));
      notifyListeners();
      return (asInt(r['coins']), null);
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('already') || msg.contains('empty') || msg.contains('expired')) {
        b.grabbed = true;
        notifyListeners();
      }
      return (0, msg);
    }
  }

  void _setSeats(dynamic raw) {
    if (raw is! List) return;
    seats = raw.map((e) => Seat.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    final mine = mySeat;
    final wasOn = micOn;
    micOn = mine != null && !mine.muted;
    if (wasOn && mine != null && mine.mutedByAdmin) _add(RoomLine('system', 'An admin turned off your mic.'));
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
        _add(RoomLine('enter', 'joined the room', user: u));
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
        _add(RoomLine('system', w == 'draw' ? 'PK ended in a draw!' : 'PK over: ${w == 'red' ? 'Red' : 'Blue'} team wins!'));
        _pkResultTimer?.cancel();
        _pkResultTimer = Timer(const Duration(seconds: 8), () {
          pkResult = null;
          notifyListeners();
        });
        notifyListeners();
      }),
      rt.on('dice', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        _add(RoomLine('dice', 'rolled the dice: ${m['value']}', user: AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map))));
        notifyListeners();
      }),
      rt.on('gift', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        final from = AppUser.fromJson(Map<String, dynamic>.from(m['from'] as Map));
        final to = AppUser.fromJson(Map<String, dynamic>.from(m['to'] as Map));
        final gift = Map<String, dynamic>.from(m['gift'] as Map);
        _add(RoomLine('gift', 'sent ${gift['name']} x${m['qty']} to ${to.name}', user: from));
        fx.add(RoomFx.gift(from: from, to: to, giftId: gift['id'] as String, giftName: gift['name'] as String, price: asInt(gift['price']), qty: asInt(m['qty'])));
        notifyListeners();
      }),
      rt.on('bag:new', (d) {
        final b = LuckyBag.fromJson(Map<String, dynamic>.from((d as Map)['bag'] as Map));
        if (!bags.any((x) => x.id == b.id)) bags.add(b);
        _add(RoomLine('gift', 'dropped a ${fmtCoins(b.coins)} coin lucky bag for ${b.parts} people', user: b.from));
        notifyListeners();
      }),
      rt.on('bag:grab', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        final id = asInt(m['id']);
        for (final b in bags) {
          if (b.id == id) b.left = asInt(m['left']);
        }
        final u = AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map));
        final from = AppUser.fromJson(Map<String, dynamic>.from(m['from'] as Map));
        _add(RoomLine('gift', 'grabbed ${fmtCoins(asInt(m['coins']))} coins from the lucky bag of ${from.name}', user: u));
        notifyListeners();
      }),
      rt.on('bag:done', (d) {
        final id = asInt((d as Map)['id']);
        bags.removeWhere((b) => b.id == id);
        notifyListeners();
      }),
      rt.on('lucky:victory', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        final u = AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map));
        _flash(victory: '${u.name} won ${m['win']} coins');
        notifyListeners();
      }),
      rt.on('room:update', (d) {
        room.addAll(Map<String, dynamic>.from(d as Map));
        notifyListeners();
      }),
      rt.on('mic:queue', (d) {
        micQueue = ((d as Map)['queue'] as List).map((e) => AppUser.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        micRequested = micQueue.any((u) => u.id == session.me?.id);
        notifyListeners();
      }),
      rt.on('mic:invite', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        if (asInt(m['rid']) != rid) return;
        micInvite = m;
        invites.add(m);
        notifyListeners();
      }),
      rt.on('mic:approved', (d) {
        micRequested = false;
        _add(RoomLine('system', 'You are on the mic now. Have fun!'));
        notifyListeners();
      }),
      rt.on('mic:declined', (d) {
        micRequested = false;
        _add(RoomLine('system', 'Your mic request was not accepted this time.'));
        notifyListeners();
      }),
      rt.on('calc', (d) {
        _setCalc(d);
        notifyListeners();
      }),
      rt.on('seat:emoji', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        final seat = asInt(m['seat']);
        final n = ++_reactNonce;
        reactions[seat] = ('${m['emoji']}', n);
        Timer(const Duration(milliseconds: 2600), () {
          if (reactions[seat]?.$2 == n) {
            reactions.remove(seat);
            notifyListeners();
          }
        });
        notifyListeners();
      }),
      rt.on('game:tod', (d) {
        tod = Map<String, dynamic>.from(d as Map);
        todNonce++;
        final u = AppUser.fromJson(Map<String, dynamic>.from(tod!['user'] as Map));
        _add(RoomLine('system', '${tod!['kind'] == 'truth' ? 'Truth' : 'Dare'} for ${u.name}: ${tod!['prompt']}'));
        _todTimer?.cancel();
        _todTimer = Timer(const Duration(seconds: 14), () {
          tod = null;
          notifyListeners();
        });
        notifyListeners();
      }),
      rt.on('music:now', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        nowPlaying = m['title'] as String?;
        nowPlayingBy = m['user'] == null ? null : AppUser.fromJson(Map<String, dynamic>.from(m['user'] as Map));
        if (nowPlaying != null) _add(RoomLine('system', '♪ ${nowPlayingBy?.name ?? 'Someone'} is playing: $nowPlaying'));
        notifyListeners();
      }),
      rt.on('chat:clear', (d) {
        final by = (d as Map)['by'] is Map ? AppUser.fromJson(Map<String, dynamic>.from(d['by'] as Map)) : null;
        lines
          ..clear()
          ..add(RoomLine('system', 'Chat was cleared by ${by?.name ?? 'an admin'}.'));
        notifyListeners();
      }),
      rt.on('room:sys', (d) {
        _add(RoomLine('system', '${(d as Map)['text']}'));
        notifyListeners();
      }),
      rt.on('room:silence', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        if (asInt(m['rid']) != rid) return;
        silencedUntil = asInt(m['untilMs']);
        _add(RoomLine('system', silencedUntil == 0 ? 'You can chat again.' : 'An admin muted you in chat for a while.'));
        notifyListeners();
      }),
      rt.on('room:role', (d) {
        final m = Map<String, dynamic>.from(d as Map);
        if (asInt(m['rid']) != rid) return;
        final role = m['role'] as String?;
        _add(RoomLine('system', role == null ? 'You are no longer part of the room staff.' : 'You are now a room ${role == 'supervisor' ? 'Supervisor' : 'Admin'}!'));
        refreshInfo();
      }),
      rt.on('room:kicked', (d) {
        error = (d as Map)['reason'] as String? ?? 'You were removed from the room';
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
      _add(RoomLine('system', 'Voice is off: AGORA_APP_ID is not set on the server'));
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
      onAudioMixingStateChanged: (state, reason) {
        if (state == AudioMixingStateType.audioMixingStateStopped || state == AudioMixingStateType.audioMixingStateFailed) {
          if (myTrack != null) {
            myTrack = null;
            myTrackPaused = false;
            _announceMusic(null);
            notifyListeners();
          }
        } else if (state == AudioMixingStateType.audioMixingStatePaused || state == AudioMixingStateType.audioMixingStatePlaying) {
          myTrackPaused = state == AudioMixingStateType.audioMixingStatePaused;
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
        error = 'Microphone permission is needed';
        notifyListeners();
        return;
      }
      _broadcaster = true;
      await engine.updateChannelMediaOptions(const ChannelMediaOptions(clientRoleType: ClientRoleType.clientRoleBroadcaster, publishMicrophoneTrack: true));
    } else if (!shouldSpeak && _broadcaster) {
      if (myTrack != null) {
        myTrack = null;
        myTrackPaused = false;
        try {
          await engine.stopAudioMixing();
        } catch (_) {}
      }
      _broadcaster = false;
      await engine.updateChannelMediaOptions(const ChannelMediaOptions(clientRoleType: ClientRoleType.clientRoleAudience, publishMicrophoneTrack: false));
    }
    if (_broadcaster) await engine.muteLocalAudioStream(!micOn);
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

  /// Turn my mic off or on. The seat shows a mic-off sign to everyone.
  Future<String?> toggleMic() async {
    final seat = mySeat;
    if (seat == null) return 'Take a seat first';
    if (seat.mutedByAdmin && !isAdmin) return 'An admin turned off your mic. Ask them to turn it back on.';
    final turnOn = !micOn;
    // feel instant: switch the sound now, then tell the server
    micOn = turnOn;
    notifyListeners();
    await _engine?.muteLocalAudioStream(!turnOn);
    final err = await seatAction(seat.no, turnOn ? 'unmute' : 'mute');
    if (err != null) {
      micOn = !turnOn;
      await _engine?.muteLocalAudioStream(turnOn);
      notifyListeners();
    }
    return err;
  }

  /// Mute or unmute everything I hear in the room (my mic is not affected).
  Future<void> toggleSpeaker() async {
    speakerOn = !speakerOn;
    notifyListeners();
    await _engine?.muteAllRemoteAudioStreams(!speakerOn);
  }

  /// Admin: every mic off, or every mic back on.
  Future<String?> setAllMics(bool muted) => _call(() async {
        final r = await session.api.post('/rooms/$rid/mics', {'muted': muted});
        _setSeats(r['seats']);
        notifyListeners();
      });

  Future<String?> sendChat(String text) async {
    final res = await session.rt.request('room:chat', {'roomId': roomId, 'text': text});
    return res['ok'] == true ? null : (res['error'] as String? ?? 'Message not sent');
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

  // ---------- mic queue and invites
  Future<void> _loadQueue() async {
    try {
      final q = await session.api.get('/rooms/$rid/mic/queue');
      micQueue = (q['queue'] as List).map((e) => AppUser.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      micRequested = micQueue.any((u) => u.id == session.me?.id);
    } catch (_) {}
  }

  Future<String?> _call(Future<dynamic> Function() f) async {
    try {
      await f();
      return null;
    } catch (e) {
      return '$e';
    }
  }

  Future<String?> requestMic() => _call(() async {
        await session.api.post('/rooms/$rid/mic/request');
        micRequested = true;
        notifyListeners();
      });
  Future<String?> cancelMicRequest() => _call(() async {
        await session.api.delete('/rooms/$rid/mic/request');
        micRequested = false;
        notifyListeners();
      });
  Future<String?> approveMic(AppUser u) => _call(() => session.api.post('/rooms/$rid/mic/approve', {'sid': u.sid}));
  Future<String?> declineMic(AppUser u) => _call(() => session.api.post('/rooms/$rid/mic/decline', {'sid': u.sid}));
  Future<String?> inviteToMic(int sid, {int? seat}) => _call(() => session.api.post('/rooms/$rid/mic/invite', {'sid': sid, if (seat != null) 'seat': seat}));
  Future<String?> answerInvite(bool yes) async {
    final inv = micInvite;
    micInvite = null;
    notifyListeners();
    if (!yes || inv == null) return null;
    return _call(() => session.api.post('/rooms/$rid/mic/accept'));
  }

  // ---------- moderation
  Future<String?> kickOut(AppUser u, int minutes) => _call(() => session.api.post('/rooms/$rid/kickout', {'sid': u.sid, 'minutes': minutes}));
  Future<String?> silence(AppUser u, int minutes) => _call(() => session.api.post('/rooms/$rid/silence', {'sid': u.sid, 'minutes': minutes}));
  Future<String?> blockUser(AppUser u) => _call(() => session.api.post('/rooms/$rid/blocks', {'sid': u.sid}));
  Future<String?> clearChat() => _call(() => session.api.post('/rooms/$rid/chat/clear'));

  // ---------- seat calculator, reactions, games
  Future<String?> setCalc(bool on) => _call(() async {
        final r = await session.api.post('/rooms/$rid/calc', {'on': on});
        _setCalc(r);
        notifyListeners();
      });
  Future<String?> react(String emoji) => _call(() => session.api.post('/rooms/$rid/seat-emoji', {'emoji': emoji}));
  Future<String?> truthOrDare(String kind) => _call(() => session.api.post('/rooms/$rid/games/tod', {'kind': kind}));
  void closeTod() {
    tod = null;
    notifyListeners();
  }

  // ---------- music (needs a seat: the song goes out through my mic stream)
  Future<String?> pickAndPlayMusic() async {
    if (_engine == null) return 'Voice is not connected yet';
    if (mySeat == null) return 'Take a seat to play music';
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty) return null;
    final f = files.first;
    final path = f.path;
    if (path == null) return 'Could not open this file';
    try {
      await _engine!.startAudioMixing(filePath: path, loopback: false, cycle: 1);
      await _engine!.adjustAudioMixingVolume(musicVolume);
      myTrack = f.name.replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), '');
      myTrackPaused = false;
      notifyListeners();
      await _announceMusic(myTrack);
      return null;
    } catch (e) {
      return 'Could not play this song ($e)';
    }
  }

  Future<void> _announceMusic(String? title) async {
    try {
      await session.api.post('/rooms/$rid/music', {'title': title});
    } catch (_) {}
  }

  Future<void> toggleMusicPause() async {
    if (_engine == null || myTrack == null) return;
    if (myTrackPaused) {
      await _engine!.resumeAudioMixing();
    } else {
      await _engine!.pauseAudioMixing();
    }
    myTrackPaused = !myTrackPaused;
    notifyListeners();
  }

  Future<void> stopMusic() async {
    if (_engine == null || myTrack == null) return;
    await _engine!.stopAudioMixing();
    myTrack = null;
    myTrackPaused = false;
    notifyListeners();
    await _announceMusic(null);
  }

  Future<void> setMusicVolume(int v) async {
    musicVolume = v;
    notifyListeners();
    await _engine?.adjustAudioMixingVolume(v);
  }

  Future<String?> sendSticker(String pack, int index) async {
    final res = await session.rt.request('room:sticker', {'roomId': roomId, 'pack': pack, 'index': index});
    return res['ok'] == true ? null : (res['error'] as String? ?? 'Sticker not sent');
  }

  Future<String?> rollDice() async {
    final res = await session.rt.request('room:dice', {'roomId': roomId});
    return res['ok'] == true ? null : (res['error'] as String? ?? 'Dice is turned off');
  }

  Future<void> close() async {
    for (final u in _unsubs) {
      u();
    }
    _unsubs.clear();
    _bannerTimer?.cancel();
    _pkResultTimer?.cancel();
    _todTimer?.cancel();
    tod = null;
    silencedUntil = 0;
    micQueue = [];
    micRequested = false;
    micInvite = null;
    calcOn = false;
    calcScores = {};
    reactions.clear();
    nowPlaying = null;
    nowPlayingBy = null;
    myTrack = null;
    pk = null;
    pkResult = null;
    bags.clear();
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
    speakerOn = true;
    _broadcaster = false;
    notifyListeners();
  }
}


/// A lucky bag dropped in the room.
class LuckyBag {
  LuckyBag({required this.id, required this.from, required this.coins, required this.parts, required this.left, required this.opensAt, required this.expiresAt, this.grabbed = false});
  factory LuckyBag.fromJson(Map<String, dynamic> j) => LuckyBag(
        id: asInt(j['id']),
        from: AppUser.fromJson(Map<String, dynamic>.from(j['from'] as Map)),
        coins: asInt(j['coins']),
        parts: asInt(j['parts']),
        left: asInt(j['left']),
        opensAt: asInt(j['opensAt']),
        expiresAt: asInt(j['expiresAt']),
        grabbed: j['grabbed'] == true,
      );
  final int id;
  final AppUser from;
  final int coins;
  final int parts;
  int left;
  final int opensAt;
  final int expiresAt;
  bool grabbed;
}

String fmtCoins(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}
