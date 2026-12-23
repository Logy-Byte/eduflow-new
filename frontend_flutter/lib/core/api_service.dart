import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  static const _requestTimeout = Duration(seconds: 15);
  factory ApiService() => _instance;
  ApiService._internal();

  String? _token;
  String? _slug;
  String? _campusId;

  /// Called when the server rejects the signed-in session (HTTP 401 on an
  /// authenticated request), for example after the password was changed on
  /// another device. The app clears the session and shows the sign-in screen.
  void Function()? onSessionExpired;

  static const sessionEndedMessage =
      'Your session has ended. Please sign in again.';

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('eduflow_token');
    _slug = prefs.getString('eduflow_slug') ?? '';
    _campusId = prefs.getString('eduflow_campus_id');
  }

  void setSession({String? token, String? slug, String? campusId}) {
    if (token != null) _token = token;
    if (slug != null) _slug = slug;
    if (campusId != null) _campusId = campusId;
  }

  void clearSession() {
    _token = null;
    _slug = null;
    _campusId = null;
  }

  Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    final customDomainHost = AppConstants.detectedCustomDomainFromHost;
    final hostSubdomain = AppConstants.detectedSubdomainFromHost;
    if (customDomainHost != null) {
      headers['X-Tenant-Host'] = customDomainHost;
    } else if (hostSubdomain != null) {
      headers['X-Tenant-Slug'] = hostSubdomain;
      headers['X-Tenant-Host'] = '$hostSubdomain.${AppConstants.baseDomain}';
    } else if (_slug != null && _slug!.isNotEmpty) {
      headers['X-Tenant-Slug'] = _slug!;
      headers['X-Tenant-Host'] = '$_slug.${AppConstants.baseDomain}';
    }
    if (_campusId != null && _campusId!.isNotEmpty) {
      headers['X-Campus-ID'] = _campusId!;
    }
    return headers;
  }

  Uri _buildUri(String path, [Map<String, dynamic>? queryParams]) {
    final base = AppConstants.apiBaseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final fullUrl = '$base$normalizedPath';
    final uri = Uri.parse(fullUrl);
    if (queryParams != null && queryParams.isNotEmpty) {
      return uri.replace(
        queryParameters: queryParams.map((k, v) => MapEntry(k, v.toString())),
      );
    }
    return uri;
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? queryParams}) async {
    final res = await http
        .get(_buildUri(path, queryParams), headers: _headers)
        .timeout(_requestTimeout);
    return _handleResponse(res, path);
  }

  Future<dynamic> post(
    String path, [
    dynamic body,
    Map<String, dynamic>? queryParams,
  ]) async {
    final res = await http
        .post(
          _buildUri(path, queryParams),
          headers: _headers,
          body: body != null ? jsonEncode(body) : null,
        )
        .timeout(_requestTimeout);
    return _handleResponse(res, path);
  }

  Future<dynamic> put(
    String path, [
    dynamic body,
    Map<String, dynamic>? queryParams,
  ]) async {
    final res = await http
        .put(
          _buildUri(path, queryParams),
          headers: _headers,
          body: body != null ? jsonEncode(body) : null,
        )
        .timeout(_requestTimeout);
    return _handleResponse(res, path);
  }

  Future<dynamic> patch(
    String path, [
    dynamic body,
    Map<String, dynamic>? queryParams,
  ]) async {
    final res = await http
        .patch(
          _buildUri(path, queryParams),
          headers: _headers,
          body: body != null ? jsonEncode(body) : null,
        )
        .timeout(_requestTimeout);
    return _handleResponse(res, path);
  }

  Future<dynamic> postMultipart(
    String path, {
    required String filename,
    required List<int> bytes,
    Map<String, String> fields = const {},
    String field = 'file',
  }) async {
    final req = http.MultipartRequest('POST', _buildUri(path));
    req.headers.addAll(_headers);
    req.fields.addAll(fields);
    req.files.add(
      http.MultipartFile.fromBytes(field, bytes, filename: filename),
    );
    final streamed = await req.send().timeout(_requestTimeout);
    final body = await streamed.stream.bytesToString();
    return _handleResponse(http.Response(body, streamed.statusCode), path);
  }

  /// A raw text response, for an endpoint that returns CSV rather than JSON.
  Future<String> getText(
    String path, {
    Map<String, dynamic>? queryParams,
  }) async {
    final res = await http
        .get(_buildUri(path, queryParams), headers: _headers)
        .timeout(_requestTimeout);
    if (res.statusCode == 401 && _token != null && _token!.isNotEmpty) {
      onSessionExpired?.call();
      throw ApiException(sessionEndedMessage, 401);
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return utf8.decode(res.bodyBytes);
    }
    String msg = 'Request failed (${res.statusCode})';
    try {
      final err = jsonDecode(utf8.decode(res.bodyBytes));
      if (err is Map && err.containsKey('detail')) {
        msg = err['detail'].toString();
      }
    } catch (_) {}
    throw ApiException(msg, res.statusCode);
  }

  /// Raw bytes, for a PDF or another binary the server generates.
  Future<List<int>> getBytes(
    String path, {
    Map<String, dynamic>? queryParams,
  }) async {
    final res = await http
        .get(_buildUri(path, queryParams), headers: _headers)
        .timeout(_requestTimeout);
    if (res.statusCode == 401 && _token != null && _token!.isNotEmpty) {
      onSessionExpired?.call();
      throw ApiException(sessionEndedMessage, 401);
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return res.bodyBytes;
    }
    String msg = 'Request failed (${res.statusCode})';
    try {
      final err = jsonDecode(utf8.decode(res.bodyBytes));
      if (err is Map && err.containsKey('detail')) {
        msg = err['detail'].toString();
      }
    } catch (_) {}
    throw ApiException(msg, res.statusCode);
  }

  Future<dynamic> delete(String path) async {
    final res = await http
        .delete(_buildUri(path), headers: _headers)
        .timeout(_requestTimeout);
    return _handleResponse(res, path);
  }

  dynamic _handleResponse(http.Response res, String path) {
    final isPublic =
        path.endsWith('/auth/login') || path.endsWith('/auth/register-school');
    if (res.statusCode == 401 &&
        !isPublic &&
        _token != null &&
        _token!.isNotEmpty) {
      onSessionExpired?.call();
      throw ApiException(sessionEndedMessage, 401);
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isEmpty) return null;
      return jsonDecode(utf8.decode(res.bodyBytes));
    } else {
      String msg = 'Request failed (${res.statusCode})';
      try {
        final err = jsonDecode(utf8.decode(res.bodyBytes));
        if (err is Map && err.containsKey('detail')) {
          msg = err['detail'].toString();
        }
      } catch (_) {}
      throw ApiException(msg, res.statusCode);
    }
  }
}

class ApiException implements Exception {
  final String message;
  final int statusCode;
  ApiException(this.message, this.statusCode);

  @override
  String toString() => message;
}
