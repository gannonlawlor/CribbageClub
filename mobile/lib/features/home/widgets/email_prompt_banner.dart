import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../config/constants.dart';
import '../../../config/theme/app_colors.dart';
import '../../../core/auth/account_info_provider.dart';

const _repromptAfter = Duration(days: 14);

/// Whether to nudge this account towards a verified email. Never when the
/// server can't send one, or within two weeks of being dismissed.
final showEmailPromptProvider = FutureProvider<bool>((ref) async {
  final info = await ref.watch(accountInfoProvider.future);
  if (info == null || !info.emailAvailable || info.emailVerified) return false;
  final prefs = await SharedPreferences.getInstance();
  final dismissed = prefs.getInt(AppConstants.emailPromptDismissedAtKey);
  if (dismissed == null) return true;
  final since = DateTime.now().difference(
    DateTime.fromMillisecondsSinceEpoch(dismissed),
  );
  return since >= _repromptAfter;
});

/// Dismissible home-screen nudge to add or verify an email.
class EmailPromptBanner extends ConsumerWidget {
  const EmailPromptBanner({super.key});

  Future<void> _dismiss(WidgetRef ref) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      AppConstants.emailPromptDismissedAtKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    ref.invalidate(showEmailPromptProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final hasEmail = ref.watch(accountInfoProvider).valueOrNull?.email != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 0, 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.accentBorder),
        color: colors.accentSubtle,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${hasEmail ? 'Verify your' : 'Add an'} email so you can recover '
              'your account.',
              style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
            ),
          ),
          TextButton(
            onPressed: () => context.push('/email-settings'),
            child: Text(
              hasEmail ? 'Verify' : 'Add',
              style: TextStyle(
                color: colors.accent,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            icon: Icon(Icons.close, size: 16, color: colors.textTertiary),
            onPressed: () => _dismiss(ref),
          ),
        ],
      ),
    );
  }
}
