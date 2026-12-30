/// Form validators shared by the account screens. The server has the final say;
/// these only catch slips before a round trip.
String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Email is required';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Enter a valid email address';
  }
  return null;
}

String? validateNewPassword(String? value) {
  if (value == null || value.isEmpty) return 'Password is required';
  if (value.length < 6) return 'Password must be at least 6 characters';
  return null;
}

String? validateCode(String? value) {
  if (!RegExp(r'^\d{6}$').hasMatch(value?.trim() ?? '')) {
    return 'Enter the 6-digit code';
  }
  return null;
}
