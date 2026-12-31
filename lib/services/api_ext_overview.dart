// Read-only overviews of the security side of Sentinel: vulnerabilities, Security Center, Aegis sensors.
// Unlike the older calls these say WHY there is no data (not logged in, forbidden for this role or scope, server
// unreachable), so a screen does not show an empty list for a failed request.
import 'dart:async';
import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';

/// The answer of one request: `data` on success, otherwise `error` is a code for `err_<code>` in the string table.
class ApiReply {
  final Map<String, dynamic>? data;
  final String? error;
  const ApiReply({this.data, this.error});
  bool get ok => data != null;
}

extension OverviewApi on ApiService {
  /// Any read of the server; a bare list comes as `items`.
  Future<ApiReply> read(String path, {bool person = false}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}$path'), headers: person ? personHeaders : headers).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = decodeAnswer(r.body);
        if (d is List) return ApiReply(data: {'items': d});
        return d is Map<String, dynamic> ? ApiReply(data: d) : const ApiReply(error: 'server');
      }
      if (r.statusCode == 401) return const ApiReply(error: 'unauthorized');
      if (r.statusCode == 403) return const ApiReply(error: 'forbidden');
      if (r.statusCode == 404) return const ApiReply(error: 'notfound');
      if (r.statusCode == 429) return const ApiReply(error: 'limited');
      return const ApiReply(error: 'server');
    } on http.SignInRefused {
      return const ApiReply(error: 'unauthorized');
    } on TimeoutException {
      return const ApiReply(error: 'timeout');
    } catch (e) {
      logApiError(path, e);
      return const ApiReply(error: 'offline');
    }
  }

}
