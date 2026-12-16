import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../config.dart';

/// Socket.IO connection used for room events and direct messages.
class Realtime {
  io.Socket? _socket;
  final _listeners = <String, List<void Function(dynamic)>>{};

  bool get connected => _socket?.connected ?? false;

  String? _token;

  void connect(String token) {
    disconnect();
    _token = token;
    // forceNew: never reuse a cached connection, it would still carry the
    // previous account's login and the server would refuse room tickets
    final s = io.io(
      apiUrl,
      io.OptionBuilder().setTransports(['websocket']).setAuth({'token': token}).disableAutoConnect().enableReconnection().enableForceNew().build(),
    );
    for (final entry in _listeners.entries) {
      for (final fn in entry.value) {
        s.on(entry.key, fn);
      }
    }
    s.connect();
    _socket = s;
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
  }

  /// Start a fresh connection with the same login (after an app resume or a failed join).
  Future<bool> reconnect() async {
    final t = _token;
    if (t == null) return false;
    connect(t);
    return _waitConnected();
  }

  Future<bool> _waitConnected([Duration max = const Duration(seconds: 6)]) async {
    final s = _socket;
    if (s == null) return false;
    if (s.connected) return true;
    final c = Completer<bool>();
    void done(dynamic _) {
      if (!c.isCompleted) c.complete(true);
    }
    s.once('connect', done);
    if (!s.active) s.connect();
    return c.future.timeout(max, onTimeout: () => false);
  }

  /// Register a listener that survives reconnects. Returns a function that removes it.
  void Function() on(String event, void Function(dynamic) fn) {
    _listeners.putIfAbsent(event, () => []).add(fn);
    _socket?.on(event, fn);
    return () {
      _listeners[event]?.remove(fn);
      _socket?.off(event, fn);
    };
  }

  void Function() onReconnect(void Function() fn) => on('connect', (_) => fn());

  Future<Map<String, dynamic>> request(String event, Map<String, dynamic> data) async {
    final c = Completer<Map<String, dynamic>>();
    if (_socket == null) return {'ok': false, 'error': 'No connection'};
    // the phone may have dropped the connection in the background: wait for it to come back
    if (!await _waitConnected()) return {'ok': false, 'error': 'No connection to the server. Check your internet.'};
    final s = _socket!;
    s.emitWithAck(event, data, ack: (dynamic res) {
      if (!c.isCompleted) c.complete(res is Map ? Map<String, dynamic>.from(res) : {'ok': false});
    });
    return c.future.timeout(const Duration(seconds: 8), onTimeout: () => {'ok': false, 'error': 'The server is not responding'});
  }
}
