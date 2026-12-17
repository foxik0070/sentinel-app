// Read-only overviews of the security side of Sentinel: vulnerabilities, Security Center, Aegis sensors.
// Unlike the older calls these say WHY there is no data (not logged in, forbidden for this role or scope, server
// unreachable), so a screen does not show an empty list for a failed request.
import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'api_service.dart';

/// The answer of one request: `data` on success, otherwise `error` is a code for `err_<code>` in the string table.
class ApiReply {
  final Map<String, dynamic>? data;
  final String? error;
  const ApiReply({this.data, this.error});
  bool get ok => data != null;
}

extension OverviewApi on ApiService {
  Future<ApiReply> _getChecked(String path) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}$path'), headers: headers).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        return d is Map<String, dynamic> ? ApiReply(data: d) : const ApiReply(error: 'server');
      }
      if (r.statusCode == 401) return const ApiReply(error: 'unauthorized');
      if (r.statusCode == 403) return const ApiReply(error: 'forbidden');
      if (r.statusCode == 404) return const ApiReply(error: 'notfound');
      if (r.statusCode == 429) return const ApiReply(error: 'limited');
      return const ApiReply(error: 'server');
    } on TimeoutException {
      return const ApiReply(error: 'timeout');
    } catch (e) {
      logApiError(path, e);
      return const ApiReply(error: 'offline');
    }
  }

  Future<ApiReply> fetchVulnerabilities() => _getChecked('/api/vulns/overview');
  Future<ApiReply> fetchSecurityCenter() => _getChecked('/api/security_center');
  Future<ApiReply> fetchAegis() => _getChecked('/api/aegis/overview');

  /// Stores the look in the account so that the web interface shows the same one. Best effort.
  Future<void> saveUserTheme(String preset) async {
    try {
      await http
          .post(Uri.parse('${storage.url}/api/user/theme'), headers: headers, body: jsonEncode({'preset': preset}))
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      logApiError('saveUserTheme', e);
    }
  }
}
