import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme/app_colors.dart';
import '../../../core/api/api_error.dart';
import '../../../core/services/account_deletion_service.dart';
import '../../../shared/widgets/cc_buttons.dart';
import '../../../shared/widgets/cc_dialog.dart';
import '../../../shared/widgets/cc_field.dart';

/// Confirms and runs account deletion. Full accounts type their password;
/// guests have none, so the dialog itself is their confirmation.
Future<void> showDeleteAccountDialog(
  BuildContext context, {
  required bool isGuest,
}) => showCcDialog<void>(
  context: context,
  builder: (_) => DeleteAccountDialog(isGuest: isGuest),
);

class DeleteAccountDialog extends ConsumerStatefulWidget {
  final bool isGuest;

  const DeleteAccountDialog({super.key, required this.isGuest});

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _passwordController = TextEditingController();
  bool _isDeleting = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_isDeleting) return;
    final password = _passwordController.text;
    if (!widget.isGuest && password.isEmpty) {
      setState(() => _error = 'Enter your password');
      return;
    }
    setState(() {
      _isDeleting = true;
      _error = null;
    });
    // Success signs out, which replaces the router and this dialog with it.
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(accountDeletionServiceProvider)
          .deleteAccount(widget.isGuest ? null : password);
      messenger.showSnackBar(
        const SnackBar(content: Text('Your account was deleted.')),
      );
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _error = e.response == null
            ? "Couldn't confirm the deletion. Check your connection and "
                  'try again.'
            : apiErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final body = TextStyle(
      color: colors.textSecondary,
      fontSize: 14,
      height: 1.35,
    );
    return PopScope(
      canPop: !_isDeleting,
      child: Padding(
        // Keep the password field above the keyboard.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: CcDialog(
          title: 'Delete account?',
          showCloseButton: false,
          actions: [
            CcSecondaryButton(
              label: _isDeleting ? 'Deleting…' : 'Delete',
              labelColor: colors.error,
              onPressed: _isDeleting ? null : _delete,
            ),
            CcPrimaryButton(
              label: 'Keep',
              height: 44,
              fontSize: 14,
              onPressed: _isDeleting ? null : () => Navigator.of(context).pop(),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                "This is permanent and can't be undone. "
                '${widget.isGuest ? 'Your profile' : 'Your profile, email'}, '
                'friends, stats and achievements are removed, and any online '
                'games in progress are resigned.',
                style: body,
              ),
              Text(
                'Finished games against other players stay in their history, '
                'with your name shown as "Deleted Player".',
                style: body,
              ),
              Text(
                'On this device, saved games (including an unfinished one) and '
                'daily puzzle progress are erased. App settings are kept.',
                style: body,
              ),
              if (!widget.isGuest)
                CcTextField(
                  label: 'Password',
                  controller: _passwordController,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _delete(),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(
                    color: colors.error,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
