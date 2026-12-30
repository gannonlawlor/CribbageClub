import 'dart:typed_data';

import 'package:cribbage_club/app.dart';
import 'package:cribbage_club/core/api/rest_client.dart';
import 'package:cribbage_club/core/auth/auth_provider.dart';
import 'package:cribbage_club/core/auth/auth_service.dart';
import 'package:cribbage_club/core/models/account_info.dart';
import 'package:cribbage_club/core/models/auth.dart';
import 'package:cribbage_club/core/models/game_state.dart';
import 'package:cribbage_club/features/auth/screens/forgot_password_screen.dart';
import 'package:cribbage_club/features/auth/screens/login_screen.dart';
import 'package:cribbage_club/features/home/widgets/email_prompt_banner.dart';
import 'package:cribbage_club/features/settings/screens/email_settings_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRestClient extends RestClient {
  _FakeRestClient({this.account = const AccountInfo()})
    : super(authService: AuthService());

  AccountInfo account;
  String? failWith;
  final calls = <String>[];

  T _reply<T>(String call, T value) {
    calls.add(call);
    if (failWith != null) {
      final options = RequestOptions(path: '/');
      throw DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 400,
          data: <String, dynamic>{'message': failWith},
        ),
      );
    }
    return value;
  }

  static const _auth = AuthResponse(token: 't2', userId: 'u1', username: 'ann');

  @override
  Future<List<GameState>> getMyActiveGames() async => [];

  @override
  Future<AccountInfo> getAccountInfo() async => account;

  @override
  Future<String> forgotPassword(String email) async =>
      _reply('forgotPassword $email', 'If it exists, a code is on its way.');

  @override
  Future<String> forgotUsername(String email) async =>
      _reply('forgotUsername $email', 'Your username is on its way.');

  @override
  Future<AuthResponse> resetPassword(
    String email,
    String code,
    String newPassword,
  ) async => _reply('reset $email $code $newPassword', _auth);

  @override
  Future<AuthResponse> register(
    String username,
    String password, {
    required String email,
    String? displayName,
  }) async => _reply('register $username $email', _auth);

  @override
  Future<void> verifyEmail(String code) async {
    _reply('verify $code', null);
    account = AccountInfo(
      email: account.email,
      emailVerified: true,
      emailAvailable: true,
    );
  }

  @override
  Future<void> resendVerification() async => _reply('resend', null);

  @override
  Future<void> changeEmail(String password, String newEmail) async {
    _reply('change $newEmail', null);
    account = AccountInfo(
      email: account.email,
      emailVerified: account.emailVerified,
      pendingEmail: newEmail,
      emailAvailable: true,
    );
  }

  @override
  Future<void> confirmEmailChange(String code) async {
    _reply('confirm $code', null);
    account = AccountInfo(
      email: account.pendingEmail,
      emailVerified: true,
      emailAvailable: true,
    );
  }
}

/// Answers every request with a 401, after running [beforeReply].
class _UnauthorizedAdapter implements HttpClientAdapter {
  Future<void> Function()? beforeReply;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await beforeReply?.call();
    return ResponseBody.fromString('', 401);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Finder field(String label) => find.descendant(
    of: find
        .ancestor(
          of: find.text(label.toUpperCase()),
          matching: find.byType(Column),
        )
        .first,
    matching: find.byType(TextFormField),
  );

  Future<void> pumpApp(
    WidgetTester tester,
    _FakeRestClient client, {
    bool signedIn = false,
    String? path,
  }) async {
    // Tall enough that nothing under test needs scrolling to.
    tester.view.physicalSize = const Size(500, 1400);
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
              initialAuth: signedIn
                  ? const AuthData(token: 't', userId: 'u1', username: 'ann')
                  : null,
            ),
          ),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    if (path != null) {
      GoRouter.of(tester.element(find.byType(Scaffold).first)).push(path);
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  group('a revoked token', () {
    late AuthService auth;
    late _UnauthorizedAdapter adapter;
    late RestClient client;
    late int expirations;

    Future<void> saveToken(String token) =>
        auth.saveAuth(token: token, userId: 'u1', username: 'ann');

    setUp(() async {
      auth = AuthService();
      await saveToken('old');
      adapter = _UnauthorizedAdapter();
      client = RestClient(authService: auth, adapter: adapter);
      expirations = 0;
      client.setOnAuthExpired(() => expirations++);
    });

    test('signs the app out, including from the account lookup', () async {
      await expectLater(
        client.getMyActiveGames(),
        throwsA(isA<DioException>()),
      );
      await expectLater(client.getAccountInfo(), throwsA(isA<DioException>()));
      expect(expirations, 2);
    });

    test('does not end a session that started since', () async {
      adapter.beforeReply = () => saveToken('new');
      await expectLater(
        client.getMyActiveGames(),
        throwsA(isA<DioException>()),
      );
      expect(expirations, 0);
    });
  });

  group('recovery screen', () {
    testWidgets('goes from login through both steps and signs in', (t) async {
      final client = _FakeRestClient();
      await pumpApp(t, client, path: '/login');
      await tap(t, 'Forgot password?');

      await t.enterText(field('Email'), 'ann@example.com');
      await tap(t, 'Send code');
      expect(find.text('If it exists, a code is on its way.'), findsOneWidget);

      await t.enterText(field('Code'), '123456');
      await t.enterText(field('New password'), 'newpassword');
      await tap(t, 'Set new password');

      expect(client.calls, [
        'forgotPassword ann@example.com',
        'reset ann@example.com 123456 newpassword',
      ]);
      expect(await AuthService().getToken(), 't2');
      expect(find.byType(ForgotPasswordScreen), findsNothing);
      expect(find.byType(LoginScreen), findsNothing);
    });

    testWidgets('a wrong code shows the error and keeps the input', (t) async {
      final client = _FakeRestClient();
      await pumpApp(t, client, path: '/forgot-password');
      await t.enterText(field('Email'), 'ann@example.com');
      await tap(t, 'Send code');
      client.failWith = 'Invalid or expired code';
      await t.enterText(field('Code'), '123456');
      await t.enterText(field('New password'), 'newpassword');
      await tap(t, 'Set new password');

      expect(find.text('Invalid or expired code'), findsOneWidget);
      expect(find.text('123456'), findsOneWidget);
    });

    testWidgets('validates before sending', (t) async {
      final client = _FakeRestClient();
      await pumpApp(t, client, path: '/forgot-password');
      await t.enterText(field('Email'), 'nope');
      await tap(t, 'Send code');

      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(client.calls, isEmpty);
    });

    testWidgets('emails the username and stays on the first step', (t) async {
      final client = _FakeRestClient();
      await pumpApp(t, client, path: '/forgot-password');
      await t.enterText(field('Email'), 'ann@example.com');
      await tap(t, 'Forgot username? Email it to me');

      expect(client.calls, ['forgotUsername ann@example.com']);
      expect(find.text('Your username is on its way.'), findsOneWidget);
      expect(find.text('Send code'), findsOneWidget);
    });
  });

  group('register form', () {
    testWidgets('requires and sends an email', (t) async {
      final client = _FakeRestClient();
      await pumpApp(t, client, path: '/login');
      await tap(t, "Don't have an account? Register");
      await t.enterText(field('Username'), 'ann');
      await t.enterText(field('Password'), 'password123');
      await tap(t, 'Register');
      expect(find.text('Email is required'), findsOneWidget);
      expect(client.calls, isEmpty);

      await t.enterText(field('Email'), 'ann@example.com');
      await tap(t, 'Register');
      expect(client.calls, ['register ann ann@example.com']);
    });

    testWidgets('a server error stays on the form', (t) async {
      final client = _FakeRestClient()..failWith = 'Username already taken';
      await pumpApp(t, client, path: '/login');
      await tap(t, "Don't have an account? Register");
      await t.enterText(field('Username'), 'ann');
      await t.enterText(field('Email'), 'ann@example.com');
      await t.enterText(field('Password'), 'password123');
      await tap(t, 'Register');

      expect(find.text('Username already taken'), findsOneWidget);
    });
  });

  group('email settings', () {
    testWidgets('adds a first email and confirms it', (t) async {
      final client = _FakeRestClient(
        account: const AccountInfo(emailAvailable: true),
      );
      await pumpApp(t, client, signedIn: true, path: '/email-settings');
      await t.enterText(field('New email'), 'ann@example.com');
      await t.enterText(field('Current password'), 'password123');
      await tap(t, 'Send code');

      await t.enterText(field('Code sent to ann@example.com'), '123456');
      await tap(t, 'Verify');

      expect(client.calls, ['change ann@example.com', 'confirm 123456']);
      expect(find.text('Verified'), findsOneWidget);
    });

    testWidgets('verifies the sign-up address and limits resends', (t) async {
      final client = _FakeRestClient(
        account: const AccountInfo(
          email: 'ann@example.com',
          emailAvailable: true,
        ),
      );
      await pumpApp(t, client, signedIn: true, path: '/email-settings');
      await tap(t, 'Resend code');
      await tap(t, 'Resend code');
      expect(client.calls, ['resend']);
      await t.pump(const Duration(seconds: 61));
      await tap(t, 'Resend code');
      expect(client.calls, ['resend', 'resend']);

      await t.enterText(field('Code sent to ann@example.com'), '123456');
      await tap(t, 'Verify');
      expect(client.calls.last, 'verify 123456');
      expect(find.text('Verified'), findsOneWidget);
    });

    testWidgets('offers no forms when the server has no email', (t) async {
      await pumpApp(
        t,
        _FakeRestClient(),
        signedIn: true,
        path: '/email-settings',
      );
      expect(find.byType(EmailSettingsScreen), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.textContaining("Email isn't available"), findsOneWidget);
    });
  });

  group('home prompt', () {
    const noEmail = AccountInfo(emailAvailable: true);

    testWidgets('shows for an account without an email until dismissed', (
      t,
    ) async {
      await pumpApp(t, _FakeRestClient(account: noEmail), signedIn: true);
      expect(find.byType(EmailPromptBanner), findsOneWidget);

      await t.tap(find.byTooltip('Dismiss'));
      await t.pumpAndSettle();
      expect(find.byType(EmailPromptBanner), findsNothing);
    });

    for (final (days, shown) in [(13, false), (15, true)]) {
      testWidgets('$days days after dismissal: shown = $shown', (t) async {
        SharedPreferences.setMockInitialValues({
          'email_prompt_dismissed_at': DateTime.now()
              .subtract(Duration(days: days))
              .millisecondsSinceEpoch,
        });
        await pumpApp(t, _FakeRestClient(account: noEmail), signedIn: true);
        expect(
          find.byType(EmailPromptBanner),
          shown ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('stays hidden when verified, unavailable or signed out', (
      t,
    ) async {
      const verified = AccountInfo(
        email: 'ann@example.com',
        emailVerified: true,
        emailAvailable: true,
      );
      await pumpApp(t, _FakeRestClient(account: verified), signedIn: true);
      expect(find.byType(EmailPromptBanner), findsNothing);
      await t.pumpWidget(const SizedBox());
      await pumpApp(t, _FakeRestClient(), signedIn: true);
      expect(find.byType(EmailPromptBanner), findsNothing);
      await t.pumpWidget(const SizedBox());
      await pumpApp(t, _FakeRestClient(account: noEmail));
      expect(find.byType(EmailPromptBanner), findsNothing);
    });
  });
}
