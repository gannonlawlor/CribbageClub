import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account_info.dart';
import 'auth_provider.dart';

/// Email state of the signed-in account; null when signed out or a guest.
/// Always read from the server, so it can't go stale across devices. Invalidate
/// it after changing or verifying the email.
final accountInfoProvider = FutureProvider<AccountInfo?>((ref) async {
  final userId = ref.watch(
    authProvider.select((a) => a.isLoggedIn && !a.isGuest ? a.userId : null),
  );
  if (userId == null) return null;
  return ref.read(restClientProvider).getAccountInfo();
});
