import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int status;
  ApiException(this.message, [this.status = 0]);
  @override
  String toString() => message;
}

/// Talks to the PHP API that sits inside your web application folder.
/// Base URL example: https://yourdomain.com/kavinesh_invoice
class Api {
  static String baseUrl = '';
  static String? token;
  static Map<String, dynamic>? user;
  static void Function()? onUnauthorized;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    baseUrl = p.getString('base_url') ?? '';
    token = p.getString('token');
    final u = p.getString('user');
    if (u != null) user = jsonDecode(u) as Map<String, dynamic>;
  }

  static Future<void> saveBaseUrl(String url) async {
    var v = url.trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    baseUrl = v;
    final p = await SharedPreferences.getInstance();
    await p.setString('base_url', v);
  }

  static Future<void> _saveSession() async {
    final p = await SharedPreferences.getInstance();
    if (token == null) {
      await p.remove('token');
      await p.remove('user');
    } else {
      await p.setString('token', token!);
      await p.setString('user', jsonEncode(user));
    }
  }

  static bool get loggedIn => token != null && token!.isNotEmpty;

  static Uri _uri(String route, [Map<String, String>? q]) {
    final params = <String, String>{'r': route, ...?q};
    return Uri.parse('$baseUrl/api/index.php').replace(queryParameters: params);
  }

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (token != null) 'X-Auth-Token': token!,
      };

  static Future<dynamic> _send(String method, String route,
      {Map<String, String>? query, Map<String, dynamic>? body}) async {
    if (baseUrl.isEmpty) throw ApiException('Server address is not set.');
    final uri = _uri(route, query);
    http.Response res;
    try {
      switch (method) {
        case 'POST':
          res = await http.post(uri, headers: _headers, body: jsonEncode(body ?? {}));
          break;
        case 'PUT':
          res = await http.put(uri, headers: _headers, body: jsonEncode(body ?? {}));
          break;
        case 'DELETE':
          res = await http.delete(uri, headers: _headers);
          break;
        default:
          res = await http.get(uri, headers: _headers);
      }
    } catch (e) {
      throw ApiException('Cannot reach the server. Check internet and server address.');
    }
    Map<String, dynamic> json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Unexpected server response (${res.statusCode}). Is the api folder uploaded?', res.statusCode);
    }
    if (res.statusCode == 401 && route != 'auth/login') {
      token = null;
      await _saveSession();
      onUnauthorized?.call();
    }
    if (json['ok'] != true) {
      throw ApiException((json['error'] ?? 'Request failed').toString(), res.statusCode);
    }
    return json;
  }

  static Future<dynamic> get(String route, {Map<String, String>? query}) async =>
      (await _send('GET', route, query: query))['data'];

  /// For endpoints that return extra top-level fields next to "ok" (reports).
  static Future<Map<String, dynamic>> getRaw(String route, {Map<String, String>? query}) async =>
      (await _send('GET', route, query: query)) as Map<String, dynamic>;

  static Future<Map<String, dynamic>> post(String route, Map<String, dynamic> body, {Map<String, String>? query}) async =>
      (await _send('POST', route, body: body, query: query)) as Map<String, dynamic>;

  static Future<Map<String, dynamic>> delete(String route, int id) async =>
      (await _send('DELETE', route, query: {'id': '$id'})) as Map<String, dynamic>;

  static Future<void> login(String username, String password) async {
    final r = await _send('POST', 'auth/login', body: {'username': username, 'password': password, 'device': 'mobile-app'});
    token = r['token'] as String;
    user = Map<String, dynamic>.from(r['user'] as Map);
    await _saveSession();
  }

  static Future<void> logout() async {
    try {
      await _send('POST', 'auth/logout', body: {});
    } catch (_) {}
    token = null;
    user = null;
    await _saveSession();
  }
}
