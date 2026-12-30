import 'package:cribbage_club/core/api/rest_client.dart';
import 'package:cribbage_club/core/api/websocket_client.dart';
import 'package:cribbage_club/core/auth/auth_provider.dart';
import 'package:cribbage_club/core/auth/auth_service.dart';
import 'package:cribbage_club/core/models/game_response.dart';
import 'package:cribbage_club/core/models/game_state.dart';
import 'package:cribbage_club/core/models/websocket_messages.dart';
import 'package:cribbage_club/features/game/state/game_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';

class _FakeRest extends RestClient {
  _FakeRest() : super(authService: AuthService());

  final loads = <String>[];

  @override
  Future<GameResponse> getGameState(String gameId) async {
    loads.add(gameId);
    return GameResponse(
      gameState: GameState(gameId: gameId, players: const []),
    );
  }
}

class _FakeSocket extends WebSocketClient {
  _FakeSocket() : super(authService: AuthService());

  bool up = false;
  final listeners = <void Function(ConnectionStatus)>[];
  void Function()? _onConnect;

  @override
  bool get isConnected => up;

  @override
  Future<void> connect({
    required void Function() onConnect,
    required void Function(StompFrame) onError,
  }) async {
    _onConnect = onConnect;
    if (up) onConnect();
  }

  @override
  void addStatusListener(void Function(ConnectionStatus) listener) =>
      listeners.add(listener);

  @override
  void subscribeToGame(
    String gameId, {
    required void Function(GameStateUpdateMessage) onStateUpdate,
  }) {}

  @override
  void subscribeToUserState({
    required void Function(GameStateUpdateMessage) onStateUpdate,
  }) {}

  @override
  void subscribeToErrors({required void Function(GameErrorMessage) onError}) {}

  void setUp(bool value) {
    up = value;
    for (final listener in listeners) {
      listener(
        value ? ConnectionStatus.connected : ConnectionStatus.reconnecting,
      );
    }
    if (value) _onConnect?.call();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only the game opened last refetches when the socket returns', () async {
    SharedPreferences.setMockInitialValues({'sound_enabled': false});
    final rest = _FakeRest();
    final socket = _FakeSocket();
    final container = ProviderContainer(
      overrides: [
        restClientProvider.overrideWithValue(rest),
        webSocketClientProvider.overrideWithValue(socket),
      ],
    );
    // Not disposed: the game and its provider both dispose the animation
    // controller, which throws. The app never disposes either.
    ConnectionStatus status(String gameId) =>
        container.read(gameNotifierProvider(gameId)).connectionStatus;

    status('a');
    await pumpEventQueue();
    expect(rest.loads, ['a']);
    socket.setUp(true);
    await pumpEventQueue();
    expect(rest.loads, ['a', 'a'], reason: 'it may have changed meanwhile');

    status('b');
    await pumpEventQueue();
    expect(rest.loads, ['a', 'a', 'b'], reason: 'just loaded, socket was up');

    socket.setUp(false);
    expect(status('a'), ConnectionStatus.reconnecting);
    expect(status('b'), ConnectionStatus.reconnecting);
    socket.setUp(true);
    await pumpEventQueue();
    expect(rest.loads, ['a', 'a', 'b', 'b']);
    expect(status('b'), ConnectionStatus.connected);
  });
}
