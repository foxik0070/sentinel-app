// Sentinel Alert inside the app: everything goes through Sentinel, the phone never has a key of Alert.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'api_ext_overview.dart' show ApiReply;
import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';

extension AlertApi on ApiService {
  Future<ApiReply> alertStatus() => _alert(() => http.get(Uri.parse('${storage.url}/api/alert/status'), headers: headers));
  Future<ApiReply> alertView(String name) => _alert(() => http.get(Uri.parse('${storage.url}/api/alert/view/$name'), headers: headers));

  /// The trap in detail. Its screens say themselves why there is no answer; an older Alert is no failure of the Sentinel.
  Future<ApiReply> alertTrap(String name, Map<String, String> params) async {
    final url = Uri.parse('${storage.url}/api/alert/view/$name').replace(queryParameters: params);
    final r = await http.ApiReads.quiet(() => _alert(() => http.get(url, headers: headers)));
    http.ApiReads.said(url);
    return r;
  }

  /// The traps in detail: totals, sources and the course of one source. The server decides whether what the attackers
  /// typed goes with them (administrators only). A server without the window answers 404 without a code.
  Future<ApiReply> alertTraps(String view, Map<String, String> params) async {
    final url = Uri.parse('${storage.url}/api/alert/traps/$view').replace(queryParameters: params);
    final r = await http.ApiReads.quiet(() => _alert(() => http.get(url, headers: headers), missing: 'old_server'));
    http.ApiReads.said(url);
    return r;
  }

  /// An address of the globe that works once. It is not logged and not kept.
  Future<ApiReply> alertTicket(String look, String lang) =>
      _alert(() => http.post(Uri.parse('${storage.url}/api/alert/ticket'), headers: headers, body: jsonEncode({'look': look, 'lang': lang})));

  /// The error is the code of the server, a code for `al_err_<code>`.
  Future<ApiReply> _alert(Future<dynamic> Function() send, {String missing = 'off'}) async {
    try {
      final r = await send().timeout(const Duration(seconds: 15));
      Object? d;
      try {
        d = decodeAnswer(r.body as String);
      } on FormatException catch (_) {}
      if (r.statusCode == 200 && d is Map<String, dynamic>) return ApiReply(data: d);
      if (r.statusCode == 401) return const ApiReply(error: 'unauthorized');
      final code = d is Map ? d['code'] : null;
      if (const {'off', 'not_allowed', 'unreachable', 'busy', 'old_alert', 'unknown_view', 'bad_request'}.contains(code)) return ApiReply(error: code as String);
      return ApiReply(error: r.statusCode == 404 ? missing : 'unreachable');
    } on http.SignInRefused {
      return const ApiReply(error: 'unauthorized');
    } catch (e) {
      logApiError('alert', e.runtimeType);
      return const ApiReply(error: 'offline');
    }
  }
}

/// The page with the globe. Another one takes its place in the tests.
abstract class GlobePage {
  void load(Uri address);
  Widget view();
  void dispose();
}

/// Keeps the globe signed in: asks for a ticket, decides which addresses the page may open, and asks once for another
/// ticket when the page is refused.
class GlobeLink extends ChangeNotifier {
  final Future<ApiReply> Function(String look, String lang) _ticket;
  final GlobePage Function(GlobeLink) _make;
  final void Function(String ip) _onAddress;
  final void Function() _onCredit;
  final DateTime Function() _now;
  GlobeLink(this._ticket, this._make, this._onAddress, this._onCredit, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  GlobePage? page;

  /// The page has drawn itself; until then its place is empty.
  bool ready = false;

  /// A code for `al_err_<code>`, or null.
  String? error;
  String _origin = '', _look = '', _lang = '';
  DateTime? _renewed;
  int _turn = 0;
  bool _disposed = false;

  /// The globe in this look and language; nothing happens when it is there already.
  void open(String look, String lang) {
    if (page != null && look == _look && lang == _lang || _turn > 0 && page == null && error == null) return;
    if (error != null && look == _look && lang == _lang) return;
    _look = look;
    _lang = lang;
    _load();
  }

  /// The person asks for it again.
  void again() {
    _renewed = null;
    _load();
  }

  Future<void> _load() async {
    final turn = ++_turn;
    error = null;
    ready = false;
    if (!_disposed) notifyListeners();
    final r = await _ticket(_look, _lang);
    if (_disposed || turn != _turn) return;
    final url = Uri.tryParse('${r.data?['url'] ?? ''}'), origin = Uri.tryParse('${r.data?['origin'] ?? ''}');
    if (r.error != null) {
      error = r.error;
    } else if (url == null || origin == null || !url.isScheme('https') || url.host.isEmpty || url.origin != origin.origin || url.path != '/sso/globe') {
      error = 'unreachable';
    } else {
      _origin = url.origin;
      (page ??= _make(this)).load(url);
    }
    notifyListeners();
  }

  /// Whether the page may open [address] in its place.
  bool mayOpen(String address) {
    final u = Uri.tryParse(address);
    if (u == null || !u.isScheme('https') || u.userInfo.isNotEmpty) return false;
    if (u.host == 'db-ip.com' && u.path.length < 2 && !u.hasPort && !u.hasQuery) {
      _onCredit();
      return false;
    }
    if (u.origin != _origin) return false;
    switch (u.path) {
      case '/sso/globe' || '/embed/globe':
        return true;
      case '/embed/globe/ended':
        refused();
      case '/embed/globe/address':
        final ip = u.queryParameters['ip'] ?? '';
        if (InternetAddress.tryParse(ip) != null) _onAddress(ip);
    }
    return false;
  }

  /// The answer of the server to the page itself.
  void answered(Uri? address, int status) {
    if (address == null || address.origin != _origin || !const {'/sso/globe', '/embed/globe'}.contains(address.path)) return;
    if (status == 401) return refused();
    failed(status == 404 ? 'old_alert' : 'unreachable');
  }

  /// The sign-in has ended: another ticket, but not twice within a minute.
  void refused() {
    final now = _now(), last = _renewed;
    if (last != null && now.difference(last) < const Duration(minutes: 1)) return failed('ended');
    _renewed = now;
    _load();
  }

  void arrived() {
    if (_disposed || ready || error != null || page == null) return;
    ready = true;
    notifyListeners();
  }

  void failed(String code) {
    if (_disposed || error == 'bad_cert') return; // the empty page after it says less
    _turn++;
    error = code;
    notifyListeners();
  }

  /// Not seen for a long time: the page goes away, the next [open] makes a new one.
  void close() {
    _turn = 0;
    page?.dispose();
    page = null;
    error = null;
  }

  @override
  void dispose() {
    _disposed = true;
    page?.dispose();
    super.dispose();
  }
}

const _system = MethodChannel('sentinel/system');

/// Cookies and stored data of the pages, after a sign-out or when a Sentinel is removed.
Future<void> forgetPages() async {
  try {
    await _system.invokeMethod('forgetPages');
  } on MissingPluginException catch (_) {
  } on PlatformException catch (e) {
    debugPrint('Pages: ${e.code}');
  }
}

/// The page the licence of the places asks for, in the browser.
void openCredit() => _system.invokeMethod('credit').catchError((Object e) => debugPrint('Credit: ${e.runtimeType}'));
