import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  String? _token;
  String? _slug;
  String? _campusId;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('eduflow_token');
    _slug = prefs.getString('eduflow_slug') ?? 'demo';
    _campusId = prefs.getString('eduflow_campus_id');
  }

  void setSession({String? token, String? slug, String? campusId}) {
    if (token != null) _token = token;
    if (slug != null) _slug = slug;
    if (campusId != null) _campusId = campusId;
  }

  void clearSession() {
    _token = null;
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
    if (_slug != null && _slug!.isNotEmpty) {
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
    final res = await http.get(_buildUri(path, queryParams), headers: _headers);
    return _handleResponse(res);
  }

  Future<dynamic> post(String path, [dynamic body]) async {
    final res = await http.post(
      _buildUri(path),
      headers: _headers,
      body: body != null ? jsonEncode(body) : null,
    );
    return _handleResponse(res);
  }

  Future<dynamic> put(String path, [dynamic body]) async {
    final res = await http.put(
      _buildUri(path),
      headers: _headers,
      body: body != null ? jsonEncode(body) : null,
    );
    return _handleResponse(res);
  }

  Future<dynamic> delete(String path) async {
    final res = await http.delete(_buildUri(path), headers: _headers);
    return _handleResponse(res);
  }

  dynamic _handleResponse(http.Response res) {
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
