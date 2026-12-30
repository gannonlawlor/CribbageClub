/// The signed-in account's email state, from GET /api/auth/me.
class AccountInfo {
  final String? email;
  final bool emailVerified;

  /// A new address waiting for its code. [email] stays active until then.
  final String? pendingEmail;

  /// Whether the server can send email at all. Older servers don't say.
  final bool emailAvailable;

  const AccountInfo({
    this.email,
    this.emailVerified = false,
    this.pendingEmail,
    this.emailAvailable = false,
  });

  factory AccountInfo.fromJson(Map<String, dynamic> json) => AccountInfo(
    email: json['email'] as String?,
    emailVerified: json['emailVerified'] as bool? ?? false,
    pendingEmail: json['pendingEmail'] as String?,
    emailAvailable: json['emailAvailable'] as bool? ?? false,
  );

  /// The address a code can be entered for right now, if any.
  String? get awaitingCode => pendingEmail ?? (emailVerified ? null : email);
}
