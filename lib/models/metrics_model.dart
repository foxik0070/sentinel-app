class MetricsModel {
  final String cpuLoad;
  final String cpuColor;
  final String ramUsage;
  final String ramColor;
  final String swapUsage;
  final String diskUsage;
  final String dbSize;
  final String uptime;
  final int activeThreads;
  final int queueDepth;
  final String aiModel;
  final bool hailoEnabled;
  final String requestsTotal;
  final String avgLatency;
  final String ragStatus;
  final List<dynamic> activeClients;

  MetricsModel({
    required this.cpuLoad,
    required this.cpuColor,
    required this.ramUsage,
    required this.ramColor,
    required this.swapUsage,
    required this.diskUsage,
    required this.dbSize,
    required this.uptime,
    required this.activeThreads,
    required this.queueDepth,
    required this.aiModel,
    required this.hailoEnabled,
    required this.requestsTotal,
    required this.avgLatency,
    required this.ragStatus,
    required this.activeClients,
  });

  static String _span(num seconds) {
    final d = Duration(seconds: seconds.round());
    return d.inDays > 0 ? '${d.inDays} d ${d.inHours % 24} h' : '${d.inHours} h ${d.inMinutes % 60} min';
  }

  factory MetricsModel.fromJson(Map<String, dynamic> json) {
    final health = json['system_health'] ?? {};
    final process = json['process_stats'] ?? {};
    final aiStats = json['ai_stats'] ?? {};
    final aiLegacy = json['ai'] ?? {};
    final system = json['system'] ?? {};

    return MetricsModel(
      cpuLoad: (health['cpu_load'] ?? json['cpu_load'] ?? 'N/A') as String,
      cpuColor: (health['cpu_color'] ?? 'val-ok') as String,
      ramUsage: (health['ram_usage'] ?? json['ram_usage'] ?? 'N/A') as String,
      ramColor: (health['ram_color'] ?? 'val-ok') as String,
      swapUsage: (health['swap_usage'] ?? json['swap'] ?? 'N/A') as String,
      diskUsage: (health['disk_usage'] ?? json['disk'] ?? 'N/A') as String,
      dbSize: (json['db_size'] ?? '0 B') as String,
      uptime: process['uptime'] as String? ??
          (json['uptime_seconds'] != null
              ? _span(json['uptime_seconds'] as num)
              : 'N/A'),
      activeThreads: (process['active_threads'] ?? system['threads'] ?? 0) as int,
      queueDepth: (process['queue_depth'] ?? json['queue_depth'] ?? 0) as int,
      aiModel: (aiStats['model'] ?? aiLegacy['model'] ?? 'Unknown') as String,
      hailoEnabled: (aiStats['hailo_enabled'] ?? aiLegacy['hailo_enabled'] ?? false) as bool,
      requestsTotal:
          (aiStats['requests_total'] ?? aiLegacy['requests_total'] ?? 0)
              .toString(),
      avgLatency: (aiStats['avg_latency'] ?? aiLegacy['avg_latency_str'] ?? '0s') as String,
      ragStatus: (json['rag_stats'] ?? json['rag_status'] ?? 'Unknown') as String,
      activeClients: (system['active_clients'] ?? []) as List<dynamic>,
    );
  }

  Map<String, dynamic> toJson() => {
    'system_health': {
      'cpu_load': cpuLoad, 'cpu_color': cpuColor,
      'ram_usage': ramUsage, 'ram_color': ramColor,
      'swap_usage': swapUsage, 'disk_usage': diskUsage,
    },
    'process_stats': {
      'uptime': uptime, 'active_threads': activeThreads, 'queue_depth': queueDepth,
    },
    'ai_stats': {
      'model': aiModel, 'hailo_enabled': hailoEnabled,
      'requests_total': requestsTotal, 'avg_latency': avgLatency,
    },
    'db_size': dbSize,
    'rag_stats': ragStatus,
    'system': {'active_clients': activeClients},
  };
}
