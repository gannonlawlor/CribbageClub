import 'package:cribbage_club/app.dart';
import 'package:cribbage_club/core/api/rest_client.dart';
import 'package:cribbage_club/core/auth/auth_provider.dart';
import 'package:cribbage_club/core/auth/auth_service.dart';
import 'package:cribbage_club/core/models/account_info.dart';
import 'package:cribbage_club/core/models/game_state.dart';
import 'package:cribbage_club/features/auth/screens/login_screen.dart';
import 'package:cribbage_club/features/settings/widgets/delete_account_dialog.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRestClient extends RestClient {
  _FakeRestClient() : super(authService: AuthService());

  /// One entry per call: a status code to fail with, 0 for no reply, null for OK.
  final replies = <int?>[];
  final passwords = <String?>[];

  @override
  Future<List<GameState>> getMyActiveGames() async => [];

  @override
  Future<AccountInfo> getAccountInfo() async => const AccountInfo();

  @override
  Future<void> deleteAccount(String? password) async {
    passwords.add(password);
    final status = replies.isEmpty ? null : replies.removeAt(0);
    if (status == null) return;
    final options = RequestOptions(path: '/api/auth/me');
    throw DioException(
      requestOptions: options,
      response: status == 0
          ? null
          : Response(
              requestOptions: options,
              statusCode: status,
              data: <String, dynamic>{'message': 'Incorrect password'},
            ),
    );
  }
}

const _accountData = <String, Object>{
  'jwt_token': 't',
  'user_id': 'u1',
  'username': 'ann',
  'is_guest': false,
  'local_game_history_index': '[]',
  'local_game_state_local_1': '{}',
  'analysis_game_1': '{}',
  'pending_analysis_uploads': '["game_1"]',
  'daily_puzzle_streak': 3,
  'daily_puzzle_last_date': '20260101',
  'celebrated_achievements_u1': <String>['FIRST_GAME'],
  'email_prompt_dismissed_at': 1,
};

const _preferences = <String, Object>{
  'sound_enabled': false,
  'theme_mode': 'light',
  'bot_difficulty': 'hard',
};

void main() {
  late _FakeRestClient client;

  setUp(() {
    client = _FakeRestClient();
    SharedPreferences.setMockInitialValues({..._accountData, ..._preferences});
  });

  Future<Set<String>> storedKeys() async =>
      (await SharedPreferences.getInstance()).getKeys();

  Future<void> openDialog(WidgetTester tester, {bool guest = false}) async {
    tester.view.physicalSize = const Size(500, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          restClientProvider.overrideWithValue(client),
          authProvider.overrideWith(
            (ref) => AuthNotifier(
              AuthService(),
              client,
              initialAuth: AuthData(
                token: 't',
                userId: 'u1',
                username: 'ann',
                isGuest: guest,
              ),
            ),
          ),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/settings');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester, [String? password]) async {
    if (password != null) {
      await tester.enterText(find.byType(TextFormField), password);
    }
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
  }

  testWidgets('deletes with the password and forgets the account', (
    tester,
  ) async {
    await openDialog(tester);
    await confirm(tester, 'secret1');

    expect(client.passwords, ['secret1']);
    expect(find.byType(DeleteAccountDialog), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Your account was deleted.'), findsOneWidget);
    expect(await storedKeys(), _preferences.keys.toSet());
  });

  testWidgets('a wrong password keeps everything', (tester) async {
    client.replies.add(400);
    await openDialog(tester);
    await confirm(tester, 'wrong');

    expect(find.text('Incorrect password'), findsOneWidget);
    expect(find.byType(DeleteAccountDialog), findsOneWidget);
    expect(await storedKeys(), containsAll(_accountData.keys));
  });

  testWidgets('asks a full account for its password first', (tester) async {
    await openDialog(tester);
    await confirm(tester);

    expect(client.passwords, isEmpty);
    expect(find.text('Enter your password'), findsOneWidget);
  });

  testWidgets('a guest is not asked for a password', (tester) async {
    await openDialog(tester, guest: true);
    expect(find.byType(TextFormField), findsNothing);
    await confirm(tester);

    expect(client.passwords, [null]);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('keeping the account sends nothing', (tester) async {
    await openDialog(tester);
    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();

    expect(client.passwords, isEmpty);
    expect(find.byType(DeleteAccountDialog), findsNothing);
    expect(await storedKeys(), containsAll(_accountData.keys));
  });

  testWidgets('a retry after a lost reply counts as deleted', (tester) async {
    client.replies.addAll([0, 401]);
    await openDialog(tester);
    await confirm(tester, 'secret1');
    expect(
      find.textContaining("Couldn't confirm the deletion"),
      findsOneWidget,
    );
    expect(await storedKeys(), containsAll(_accountData.keys));

    await confirm(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(await storedKeys(), _preferences.keys.toSet());
  });
}
