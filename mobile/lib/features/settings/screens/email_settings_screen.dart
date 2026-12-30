import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/theme/app_colors.dart';
import '../../../core/api/api_error.dart';
import '../../../core/auth/account_info_provider.dart';
import '../../../core/auth/auth_provider.dart';
import '../../../core/models/account_info.dart';
import '../../../shared/utils/navigation.dart';
import '../../../shared/utils/validators.dart';
import '../../../shared/widgets/cc_buttons.dart';
import '../../../shared/widgets/cc_field.dart';
import '../../../shared/widgets/cc_screen.dart';
import '../../../shared/widgets/cc_swipe_back.dart';
import '../../../shared/widgets/loading_overlay.dart';

/// Add, verify or change the email used to recover the account.
class EmailSettingsScreen extends ConsumerStatefulWidget {
  const EmailSettingsScreen({super.key});

  @override
  ConsumerState<EmailSettingsScreen> createState() =>
      _EmailSettingsScreenState();
}

class _EmailSettingsScreenState extends ConsumerState<EmailSettingsScreen> {
  static const _resendDelay = Duration(seconds: 60);

  final _codeFormKey = GlobalKey<FormState>();
  final _changeFormKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  Timer? _resendTimer;
  bool _changing = false;
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _codeController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() request) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await request();
      ref.invalidate(accountInfoProvider);
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _submitCode(AccountInfo info) {
    if (!_codeFormKey.currentState!.validate()) return;
    final code = _codeController.text.trim();
    final client = ref.read(restClientProvider);
    _run(() async {
      if (info.pendingEmail != null) {
        await client.confirmEmailChange(code);
      } else {
        await client.verifyEmail(code);
      }
      _codeController.clear();
    });
  }

  void _resend() => _run(() async {
    await ref.read(restClientProvider).resendVerification();
    _resendTimer = Timer(_resendDelay, () {
      if (mounted) setState(() {});
    });
  });

  void _submitChange() {
    if (!_changeFormKey.currentState!.validate()) return;
    _run(() async {
      await ref
          .read(restClientProvider)
          .changeEmail(_passwordController.text, _emailController.text.trim());
      _passwordController.clear();
      _emailController.clear();
      _codeController.clear();
      _changing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountInfoProvider);

    return CcSwipeBack(
      onBack: () => context.backOrHome(),
      child: Scaffold(
        body: SafeArea(
          child: LoadingOverlay(
            isLoading: _isLoading,
            child: Column(
              children: [
                CcScreenHeader(
                  title: 'Email',
                  onBack: () => context.backOrHome(),
                ),
                Expanded(
                  child: account.when(
                    skipLoadingOnRefresh: true,
                    data: (info) => info == null
                        ? const CcMessage(title: 'Sign in to manage your email')
                        : _content(info),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, _) => CcMessage(
                      title: "Couldn't load your account",
                      action: 'Try again',
                      onAction: () => ref.invalidate(accountInfoProvider),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(AccountInfo info) {
    final colors = context.appColors;
    final body = TextStyle(
      color: colors.textSecondary,
      fontSize: 14,
      height: 1.4,
    );
    final showChangeForm =
        _changing || (info.email == null && info.pendingEmail == null);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (info.email != null) ...[
                Text(
                  info.email!,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  info.emailVerified ? 'Verified' : 'Unverified',
                  style: TextStyle(color: colors.textTertiary, fontSize: 13),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                'A verified email lets you recover your account if you forget '
                'your username or password.',
                style: body,
              ),
              const SizedBox(height: 24),
              if (!info.emailAvailable)
                Text(
                  "Email isn't available on this server right now. Your account "
                  'works normally without it.',
                  style: body,
                )
              else ...[
                if (info.awaitingCode != null && !_changing) ..._codeForm(info),
                if (showChangeForm)
                  ..._changeForm(info)
                else
                  CcSecondaryButton(
                    label: 'Use a different email',
                    onPressed: () => setState(() {
                      _changing = true;
                      _error = null;
                    }),
                  ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.error),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _codeForm(AccountInfo info) => [
    Form(
      key: _codeFormKey,
      child: CcTextField(
        label: 'Code sent to ${info.awaitingCode}',
        hint: '6-digit code',
        controller: _codeController,
        validator: validateCode,
        keyboardType: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submitCode(info),
      ),
    ),
    const SizedBox(height: 16),
    CcPrimaryButton(
      label: 'Verify',
      onPressed: _isLoading ? null : () => _submitCode(info),
    ),
    const SizedBox(height: 12),
    // A pending change is re-sent by asking again, which needs the password.
    if (info.pendingEmail == null) ...[
      CcSecondaryButton(
        label: 'Resend code',
        onPressed: _isLoading || (_resendTimer?.isActive ?? false)
            ? null
            : _resend,
      ),
      const SizedBox(height: 12),
    ],
  ];

  List<Widget> _changeForm(AccountInfo info) => [
    Form(
      key: _changeFormKey,
      child: Column(
        children: [
          CcTextField(
            label: 'New email',
            controller: _emailController,
            validator: validateEmail,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          const SizedBox(height: 16),
          CcTextField(
            label: 'Current password',
            controller: _passwordController,
            validator: (value) =>
                (value ?? '').isEmpty ? 'Password is required' : null,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitChange(),
          ),
        ],
      ),
    ),
    const SizedBox(height: 16),
    CcPrimaryButton(
      label: 'Send code',
      onPressed: _isLoading ? null : _submitChange,
    ),
    if (_changing) ...[
      const SizedBox(height: 12),
      CcSecondaryButton(
        label: 'Cancel',
        onPressed: () => setState(() {
          _changing = false;
          _error = null;
        }),
      ),
    ],
  ];
}
