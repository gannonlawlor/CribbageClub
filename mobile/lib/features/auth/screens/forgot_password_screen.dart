import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/theme/app_colors.dart';
import '../../../core/api/api_error.dart';
import '../../../core/auth/auth_provider.dart';
import '../../../shared/utils/navigation.dart';
import '../../../shared/utils/validators.dart';
import '../../../shared/widgets/cc_buttons.dart';
import '../../../shared/widgets/cc_field.dart';
import '../../../shared/widgets/cc_screen.dart';
import '../../../shared/widgets/cc_swipe_back.dart';
import '../../../shared/widgets/loading_overlay.dart';

/// Forgotten password: ask for the email, then take the emailed code and a new
/// password. Copy never says whether an address has an account.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _enteringCode = false;
  bool _isLoading = false;
  String? _message;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Loading and errors live here rather than in [authProvider], whose changes
  /// can rebuild the router and drop what's been typed.
  Future<void> _run(Future<void> Function() request) async {
    if (_isLoading || !_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _message = null;
    });
    try {
      await request();
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendCode() => _run(() async {
    final message = await ref
        .read(restClientProvider)
        .forgotPassword(_emailController.text.trim());
    if (!mounted) return;
    setState(() {
      _enteringCode = true;
      _message = message;
    });
  });

  Future<void> _sendUsername() => _run(() async {
    final message = await ref
        .read(restClientProvider)
        .forgotUsername(_emailController.text.trim());
    if (mounted) setState(() => _message = message);
  });

  // Signing in rebuilds the router at home, so success needs no navigation.
  Future<void> _reset() => _run(
    () => ref
        .read(authProvider.notifier)
        .resetPassword(
          email: _emailController.text.trim(),
          code: _codeController.text.trim(),
          newPassword: _passwordController.text,
        ),
  );

  void _startOver() {
    _codeController.clear();
    _passwordController.clear();
    setState(() {
      _enteringCode = false;
      _error = null;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return CcSwipeBack(
      onBack: () => context.backOrHome(),
      child: Scaffold(
        body: SafeArea(
          child: LoadingOverlay(
            isLoading: _isLoading,
            child: Column(
              children: [
                CcScreenHeader(
                  title: 'Recover your account',
                  onBack: () => context.backOrHome(),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_message != null) ...[
                                Text(
                                  _message!,
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 20),
                              ],
                              ...(_enteringCode ? _codeStep() : _emailStep()),
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: colors.error),
                                ),
                              ],
                              const SizedBox(height: 24),
                              CcPrimaryButton(
                                label: _enteringCode
                                    ? 'Set new password'
                                    : 'Send code',
                                onPressed: _isLoading
                                    ? null
                                    : (_enteringCode ? _reset : _sendCode),
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: _isLoading
                                    ? null
                                    : (_enteringCode
                                          ? _startOver
                                          : _sendUsername),
                                child: Text(
                                  _enteringCode
                                      ? 'Use a different email or get a new code'
                                      : 'Forgot username? Email it to me',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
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

  List<Widget> _emailStep() => [
    CcTextField(
      key: const ValueKey('email'),
      label: 'Email',
      hint: 'The verified email on your account',
      controller: _emailController,
      validator: validateEmail,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _sendCode(),
    ),
  ];

  List<Widget> _codeStep() => [
    CcTextField(
      key: const ValueKey('code'),
      label: 'Code',
      hint: '6-digit code',
      controller: _codeController,
      validator: validateCode,
      keyboardType: TextInputType.number,
      autofillHints: const [AutofillHints.oneTimeCode],
    ),
    const SizedBox(height: 16),
    CcTextField(
      key: const ValueKey('new-password'),
      label: 'New password',
      controller: _passwordController,
      validator: validateNewPassword,
      obscureText: true,
      autofillHints: const [AutofillHints.newPassword],
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _reset(),
    ),
  ];
}
