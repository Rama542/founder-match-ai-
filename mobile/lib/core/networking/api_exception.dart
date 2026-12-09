import 'package:dio/dio.dart';

/// Normalised API failure. Every screen shows [message] and can branch on [code].
class ApiException implements Exception {
  ApiException(this.code, this.message, {this.status, this.details});

  final String code;
  final String message;
  final int? status;
  final Object? details;

  bool get isOffline => code == 'OFFLINE';
  bool get isUnauthorized => status == 401;
  bool get isNotFound => status == 404;
  bool get isNotConfigured =>
      code == 'NOT_CONFIGURED' || code == 'AI_PROVIDER_NOT_CONFIGURED';

  factory ApiException.fromDio(DioException e) {
    if (e.error is ApiException) return e.error as ApiException;
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
        return ApiException(
          'OFFLINE',
          "You're currently offline or the server is unreachable.",
        );
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return ApiException(
          'TIMEOUT',
          'The request took too long. Please try again.',
        );
      default:
        break;
    }
    final data = e.response?.data;
    if (data is Map && data['error'] is Map) {
      final err = data['error'] as Map;
      return ApiException(
        err['code']?.toString() ?? 'ERROR',
        err['message']?.toString() ?? 'Something went wrong',
        status: e.response?.statusCode,
        details: err['details'],
      );
    }
    return ApiException(
      'ERROR',
      'Something went wrong. Please try again.',
      status: e.response?.statusCode,
    );
  }

  static ApiException from(Object e) {
    if (e is ApiException) return e;
    if (e is DioException) return ApiException.fromDio(e);
    return ApiException('ERROR', 'Something went wrong. Please try again.');
  }

  @override
  String toString() => message;
}
