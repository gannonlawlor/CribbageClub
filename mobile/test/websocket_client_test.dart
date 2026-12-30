import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cribbage_club/core/api/websocket_client.dart';
import 'package:cribbage_club/core/auth/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuth extends AuthService {
  @override
  Future<String?> getToken() async => 'token';
}

/// Just enough STOMP over SockJS to accept a connection, record the frames it
/// receives and push messages back.
class _StompServer {
  final HttpServer _http;
  final sockets = <WebSocket>[];
  final frames = <String>[];

  _StompServer._(this._http) {
    _http.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      socket.add('o');
      socket.listen((data) {
        for (final frame in jsonDecode(data as String) as List) {
          _receive(socket, frame as String);
        }
      }, onDone: () => sockets.remove(socket));
    });
  }

  static Future<_StompServer> start() async =>
      _StompServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  String get url => 'http://127.0.0.1:${_http.port}/ws';

  void _receive(WebSocket socket, String frame) {
    if (frame.trim().isEmpty) return;
    frames.add(frame);
    if (frame.startsWith('CONNECT')) {
      _send(socket, 'CONNECTED\nversion:1.2\n\n\x00');
    } else if (frame.startsWith('DISCONNECT')) {
      _send(socket, 'RECEIPT\nreceipt-id:${_header(frame, 'receipt')}\n\n\x00');
    }
  }

  void _send(WebSocket socket, String frame) =>
      socket.add('a${jsonEncode([frame])}');

  static String _header(String frame, String name) => frame
      .split('\n')
      .firstWhere((line) => line.startsWith('$name:'))
      .substring(name.length + 1);

  int count(String command) =>
      frames.where((frame) => frame.startsWith('$command\n')).length;

  /// Sends [body] to the newest subscription for [destination].
  void push(String destination, Object body) {
    final subscribe = frames.lastWhere(
      (frame) =>
          frame.startsWith('SUBSCRIBE') &&
          _header(frame, 'destination') == destination,
    );
    _send(
      sockets.last,
      'MESSAGE\ncontent-type:application/json\nsubscription:${_header(subscribe, 'id')}\nmessage-id:1\n'
      'destination:$destination\n\n${jsonEncode(body)}\x00',
    );
  }

  Future<void> stop() => _http.close(force: true);
}

Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('Timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  late _StompServer server;
  late WebSocketClient client;

  setUp(() async {
    server = await _StompServer.start();
    client = WebSocketClient(authService: _FakeAuth(), url: server.url);
  });

  tearDown(() async {
    client.reset();
    await server.stop();
  });

  test('delivers notifications as raw JSON of any type', () async {
    final received = <Map<String, dynamic>>[];
    client.subscribeToNotifications(onNotification: received.add);
    await client.connectIfNeeded();
    await _until(() => server.count('SUBSCRIBE') == 1);

    server.push('/user/queue/notifications', {'type': 'ANYTHING', 'n': 1});
    await _until(() => received.isNotEmpty);
    expect(received.single, {'type': 'ANYTHING', 'n': 1});
  });

  test(
    'every subscriber gets each notification over one subscription',
    () async {
      final first = <Map<String, dynamic>>[];
      final second = <Map<String, dynamic>>[];
      client.subscribeToNotifications(onNotification: first.add);
      await client.connectIfNeeded();
      await _until(() => server.count('SUBSCRIBE') == 1);
      client.subscribeToNotifications(onNotification: second.add);

      server.push('/user/queue/notifications', {'type': 'A'});
      await _until(() => second.isNotEmpty);
      expect(first, [
        {'type': 'A'},
      ]);
      expect(second, first);
      expect(server.count('SUBSCRIBE'), 1);
    },
  );

  test('status listeners are independent and survive a reset', () async {
    final kept = <ConnectionStatus>[];
    final removed = <ConnectionStatus>[];
    client.addStatusListener(kept.add);
    client.addStatusListener(removed.add);
    await client.connectIfNeeded();
    await _until(() => client.status == ConnectionStatus.connected);
    expect(kept, [ConnectionStatus.connecting, ConnectionStatus.connected]);
    expect(removed, kept);

    client.removeStatusListener(removed.add);
    client.reset();
    expect(kept.last, ConnectionStatus.disconnected);
    expect(removed, hasLength(2));
  });

  test('disconnect closes the socket and stays closed', () async {
    await client.connectIfNeeded();
    await _until(() => client.isConnected);

    client.disconnect();
    expect(client.isConnected, isFalse);
    expect(client.status, ConnectionStatus.disconnected);
    await _until(() => server.sockets.isEmpty);

    // Longer than the first reconnect backoff.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(server.count('CONNECT'), 1);
  });

  test('reconnecting restores subscriptions', () async {
    final received = <Map<String, dynamic>>[];
    client.subscribeToNotifications(onNotification: received.add);
    await client.connectIfNeeded();
    await _until(() => client.isConnected);
    client.disconnect();

    client.reconnectIfNeeded();
    await _until(() => server.count('SUBSCRIBE') == 2);
    server.push('/user/queue/notifications', {'type': 'A'});
    await _until(() => received.isNotEmpty);
  });

  test('a disconnect while still dialing wins', () async {
    final dialing = client.connectIfNeeded();
    client.disconnect();
    await dialing;
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(client.isConnected, isFalse);
    expect(server.sockets, isEmpty);
  });

  test('a game takes over a socket matchmaking opened', () async {
    await client.connectIfNeeded();
    await _until(() => client.isConnected);

    var joins = 0;
    await client.connect(onConnect: () => joins++, onError: (_) {});
    expect(joins, 1, reason: 'already connected');

    client.disconnect();
    client.reconnectIfNeeded();
    await _until(() => joins == 2);
    expect(server.sockets, hasLength(1));
  });

  test('connecting twice at once opens one socket', () async {
    var joins = 0;
    final first = client.connectIfNeeded();
    await client.connect(onConnect: () => joins++, onError: (_) {});
    await first;
    await _until(() => joins == 1);

    expect(server.count('CONNECT'), 1);
  });

  test('reset forgets subscriptions and does not reconnect', () async {
    client.subscribeToNotifications(onNotification: (_) {});
    await client.connectIfNeeded();
    await _until(() => server.count('SUBSCRIBE') == 1);

    client.reset();
    client.reconnectIfNeeded();
    await client.connectIfNeeded();
    await _until(() => client.isConnected);
    expect(server.count('SUBSCRIBE'), 1);
  });
}
