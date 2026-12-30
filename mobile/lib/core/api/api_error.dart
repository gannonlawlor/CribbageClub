import 'package:dio/dio.dart';

/// The server's message for a failed request, ready to show inline.
String apiErrorMessage(DioException e) {
  final data = e.response?.data;
  if (data is Map<String, dynamic>) {
    return (data['message'] ?? data['error'] ?? 'Request failed').toString();
  }
  return e.message ?? 'Request failed';
}
