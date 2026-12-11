class IssueModel {
  final String key;
  final String status;
  final String channelType;
  final String lastSeen;
  final int missingCount;
  final String host;
  final String cluster;
  final String logFile;
  final String lastLine;
  final String severity;

  IssueModel({
    required this.key,
    required this.status,
    required this.channelType,
    required this.lastSeen,
    required this.missingCount,
    required this.host,
    required this.cluster,
    required this.logFile,
    required this.lastLine,
    required this.severity,
  });

  factory IssueModel.fromJson(Map<String, dynamic> json) {
    return IssueModel(
      key: json['key'] ?? '',
      status: json['status'] ?? '',
      channelType: json['channel_type'] ?? 'general',
      lastSeen: json['last_seen'] ?? '',
      missingCount: json['missing_count'] ?? 0,
      host: json['host'] ?? 'Unknown',
      cluster: json['cluster'] ?? 'UNKNOWN',
      logFile: json['log_file'] ?? '',
      lastLine: json['last_line'] ?? '',
      severity: json['severity'] ?? 'WARNING',
    );
  }

  Map<String, dynamic> toJson() => {
    'key': key,
    'status': status,
    'channel_type': channelType,
    'last_seen': lastSeen,
    'missing_count': missingCount,
    'host': host,
    'cluster': cluster,
    'log_file': logFile,
    'last_line': lastLine,
    'severity': severity,
  };
}
