import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain_error.dart';

/// Talks to the decision-service (`docs/api/decision-api.yaml`). Every
/// failure becomes a [DomainError]: the API's status maps to its code, and a
/// network failure is `unavailable`. The JWT stays in memory only.
class ApiClient {
  ApiClient(this.baseUrl, {http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  /// `/api/v1` (same origin, through the nginx proxy) or an absolute URL.
  final String baseUrl;
  final http.Client _http;

  /// The bearer token from `POST /auth/login`; null when signed out.
  String? token;

  Future<dynamic> get(String path, {Map<String, Object?>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, {Object? body}) =>
      _send('POST', path, body: body);

  Future<dynamic> patch(String path, {Object? body}) =>
      _send('PATCH', path, body: body);

  Uri uri(String path, [Map<String, Object?>? query]) {
    final root = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final relative = path.startsWith('/') ? path.substring(1) : path;
    final resolved = Uri.base.resolve(root).resolve(relative);
    if (query == null) return resolved;
    final params = <String, dynamic>{};
    query.forEach((key, value) {
      if (value == null) return;
      params[key] = value is Iterable
          ? [for (final item in value) '$item']
          : '$value';
    });
    return resolved.replace(queryParameters: params);
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
  }) async {
    final request = http.Request(method, uri(path, query));
    request.headers['Accept'] = 'application/json';
    final bearer = token;
    if (bearer != null) request.headers['Authorization'] = 'Bearer $bearer';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request));
    } catch (_) {
      throw const DomainError(
        'unavailable',
        'The decision-service is unreachable',
      );
    }

    final text = utf8.decode(response.bodyBytes);
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      return text.isEmpty ? null : jsonDecode(text);
    }
    var message = 'HTTP $status';
    try {
      final problem = jsonDecode(text);
      if (problem is Map) {
        message = (problem['detail'] ?? problem['title'] ?? message).toString();
      }
    } catch (_) {
      // Not a problem body: keep the status.
    }
    throw DomainError(_code(status), message);
  }

  static String _code(int status) => switch (status) {
    400 => 'invalid',
    401 => 'unauthorized',
    403 => 'forbidden',
    404 => 'not_found',
    409 => 'conflict',
    422 => 'invalid',
    _ => 'unavailable',
  };
}
