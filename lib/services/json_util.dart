
/// A flag from the server: SQLite columns come as 0/1, computed values as true/false.
bool asBool(dynamic v, {bool orElse = false}) {
  if (v == null) return orElse;
  if (v is bool) return v;
  if (v is num) return v != 0;
  return const {'1', 'true', 'yes', 'on'}.contains('$v'.toLowerCase());
}

bool sameHost(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

bool agentOnline(Map<String, dynamic>? agent) => '${agent?['status']}'.toLowerCase() == 'online';

/// A machine that registered itself and waits for approval: neither online nor silent.
bool agentWaiting(Map<String, dynamic>? agent) => const [0, '0', false].contains(agent?['approved']);

/// A maintenance window that has not ended yet.
bool inMaintenance(Map<String, dynamic>? agent, {DateTime? now}) {
  final until = DateTime.tryParse('${agent?['maintenance_until'] ?? ''}');
  return until != null && until.isAfter(now ?? DateTime.now());
}

/// The name of a check for a person when the server sends it, otherwise the internal one.
String checkName(Map<dynamic, dynamic> p) => '${p['plugin_label'] ?? p['plugin'] ?? p['name'] ?? '–'}';

/// The internal name for a small line under [checkName]; nothing when it is the title already.
List<String> checkId(Map<dynamic, dynamic> p) => [if (p['plugin_label'] != null && p['plugin_label'] != p['plugin']) '${p['plugin']}'];
