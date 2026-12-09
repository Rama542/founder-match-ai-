import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';

typedef Json = Map<String, dynamic>;

/// Dio wrapper with:
/// * bearer-token injection,
/// * transparent refresh on 401 with a single in-flight refresh shared by all callers
///   (prevents duplicate refresh requests that would trip refresh-token reuse detection),
/// * unwrapping of the `{success, data, message}` envelope into typed errors.
class ApiClient {
  ApiClient(this.tokens, {required this.onSessionExpired}) {
    dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 60),
        headers: {
          if (kIsWeb) 'X-FM-Client': 'web',
          'X-FM-Platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
        },
      ),
    );
    if (kIsWeb) {
      // Send/receive the HttpOnly refresh cookie on cross-origin requests.
      // ignore: avoid_dynamic_calls
      (dio.httpClientAdapter as dynamic).withCredentials = true;
    }
    dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) {
          final t = tokens.accessToken;
          if (t != null && options.extra['skipAuth'] != true) {
            options.headers['Authorization'] = 'Bearer $t';
          }
          handler.next(options);
        },
      ),
    );
    dio.interceptors.add(InterceptorsWrapper(onError: _onError));
  }

  final TokenStorage tokens;
  final Future<void> Function() onSessionExpired;
  late final Dio dio;
  Completer<bool>? _refreshing;

  /// Called by the session manager after login/refresh.
  void Function(Json data)? onTokensRefreshed;

  Future<void> _onError(DioException e, ErrorInterceptorHandler handler) async {
    final req = e.requestOptions;
    final status = e.response?.statusCode;
    final body = e.response?.data;
    final err = body is Map ? body['error'] : null;
    final code = err is Map ? err['code'] : null;
    final isAuthCall =
        req.path.startsWith('/auth/refresh') ||
        req.path.startsWith('/auth/login');
    if (status == 401 &&
        !isAuthCall &&
        req.extra['retried'] != true &&
        code != 'INVALID_CREDENTIALS') {
      final ok = await refresh();
      if (ok) {
        try {
          req.extra['retried'] = true;
          req.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
          final res = await dio.fetch<dynamic>(req);
          return handler.resolve(res);
        } on DioException catch (err) {
          return handler.next(err);
        }
      }
      await onSessionExpired();
    }
    handler.next(e);
  }

  /// Single-flight refresh. Returns true when a new access token was obtained.
  Future<bool> refresh() {
    if (_refreshing != null) return _refreshing!.future;
    final c = Completer<bool>();
    _refreshing = c;
    () async {
      try {
        final rt = await tokens.readRefreshToken();
        if (!kIsWeb && rt == null) return c.complete(false);
        final res = await dio.post<dynamic>(
          '/auth/refresh',
          data: kIsWeb ? <String, dynamic>{} : {'refreshToken': rt},
          options: Options(extra: {'skipAuth': true}),
        );
        final data = (res.data as Map)['data'] as Json;
        final t = data['tokens'] as Json;
        await tokens.saveTokens(
          accessToken: t['accessToken'] as String,
          refreshToken: t['refreshToken'] as String?,
        );
        onTokensRefreshed?.call(data);
        c.complete(true);
      } catch (_) {
        c.complete(false);
      } finally {
        _refreshing = null;
      }
    }();
    return c.future;
  }

  Future<T> _wrap<T>(Future<Response<dynamic>> Function() call) async {
    try {
      final res = await call();
      final body = res.data;
      if (body is Map && body.containsKey('success')) return body['data'] as T;
      return body as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<T> get<T>(String path, {Map<String, dynamic>? query}) =>
      _wrap(() => dio.get<dynamic>(path, queryParameters: _clean(query)));
  Future<T> post<T>(String path, {Object? data, Map<String, dynamic>? query}) =>
      _wrap(
        () => dio.post<dynamic>(
          path,
          data: data ?? <String, dynamic>{},
          queryParameters: _clean(query),
        ),
      );
  Future<T> patch<T>(String path, {Object? data}) =>
      _wrap(() => dio.patch<dynamic>(path, data: data));
  Future<T> put<T>(String path, {Object? data}) =>
      _wrap(() => dio.put<dynamic>(path, data: data));
  Future<T> delete<T>(String path, {Object? data}) =>
      _wrap(() => dio.delete<dynamic>(path, data: data));

  /// Multipart upload with progress reporting.
  Future<Json> upload(
    String purpose,
    List<int> bytes,
    String filename, {
    void Function(double)? onProgress,
  }) => _wrap(
    () => dio.post<dynamic>(
      '/uploads',
      queryParameters: {'purpose': purpose},
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      }),
      onSendProgress: (s, t) => onProgress?.call(t > 0 ? s / t : 0),
    ),
  );

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    final out = <String, dynamic>{};
    q.forEach((k, v) {
      if (v == null) return;
      if (v is List) {
        if (v.isNotEmpty) out[k] = v.join(',');
      } else if (v is String && v.isEmpty) {
        return;
      } else {
        out[k] = v;
      }
    });
    return out;
  }
}
