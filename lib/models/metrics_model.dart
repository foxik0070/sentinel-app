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

  factory MetricsModel.fromJson(Map<String, dynamic> json) {
    final health = json['system_health'] ?? {};
    final process = json['process_stats'] ?? {};
    final aiStats = json['ai_stats'] ?? {};
    final aiLegacy = json['ai'] ?? {};
    final system = json['system'] ?? {};

    return MetricsModel(
      cpuLoad: health['cpu_load'] ?? json['cpu_load'] ?? 'N/A',
      cpuColor: health['cpu_color'] ?? 'val-ok',
      ramUsage: health['ram_usage'] ?? json['ram_usage'] ?? 'N/A',
      ramColor: health['ram_color'] ?? 'val-ok',
      swapUsage: health['swap_usage'] ?? json['swap'] ?? 'N/A',
      diskUsage: health['disk_usage'] ?? json['disk'] ?? 'N/A',
      dbSize: json['db_size'] ?? '0 B',
      uptime: process['uptime'] ??
          (json['uptime_seconds'] != null
              ? '${json['uptime_seconds']}s'
              : 'N/A'),
      activeThreads: process['active_threads'] ?? system['threads'] ?? 0,
      queueDepth: process['queue_depth'] ?? json['queue_depth'] ?? 0,
      aiModel: aiStats['model'] ?? aiLegacy['model'] ?? 'Unknown',
      hailoEnabled: aiStats['hailo_enabled'] ?? aiLegacy['hailo_enabled'] ?? false,
      requestsTotal:
          (aiStats['requests_total'] ?? aiLegacy['requests_total'] ?? 0)
              .toString(),
      avgLatency: aiStats['avg_latency'] ?? aiLegacy['avg_latency_str'] ?? '0s',
      ragStatus: json['rag_stats'] ?? json['rag_status'] ?? 'Unknown',
      activeClients: system['active_clients'] ?? [],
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
