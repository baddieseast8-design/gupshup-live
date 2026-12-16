import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../config.dart';

/// Socket.IO connection used for room events and direct messages.
class Realtime {
  io.Socket? _socket;
  final _listeners = <String, List<void Function(dynamic)>>{};

  bool get connected => _socket?.connected ?? false;

  void connect(String token) {
    disconnect();
    final s = io.io(
      apiUrl,
      io.OptionBuilder().setTransports(['websocket']).setAuth({'token': token}).disableAutoConnect().enableReconnection().build(),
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

  Future<Map<String, dynamic>> request(String event, Map<String, dynamic> data) {
    final c = Completer<Map<String, dynamic>>();
    final s = _socket;
    if (s == null) return Future.value({'ok': false, 'error': 'No connection'});
    s.emitWithAck(event, data, ack: (dynamic res) {
      if (!c.isCompleted) c.complete(res is Map ? Map<String, dynamic>.from(res) : {'ok': false});
    });
    return c.future.timeout(const Duration(seconds: 8), onTimeout: () => {'ok': false, 'error': 'The server is not responding'});
  }
}
