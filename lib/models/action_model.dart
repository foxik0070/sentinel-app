class ActionModel {
  final int id;
  final String cluster;
  final String node;
  final String command;
  final String reason;
  final String status;
  final int riskScore;
  final List<String> riskReasons;
  final String? dryRunOutput;
  final String mode;
  final DateTime createdAt;
  final String? output;

  ActionModel({
    required this.id,
    required this.cluster,
    required this.node,
    required this.command,
    required this.reason,
    required this.status,
    required this.riskScore,
    required this.riskReasons,
    this.dryRunOutput,
    required this.mode,
    required this.createdAt,
    this.output,
  });

  factory ActionModel.fromJson(Map<String, dynamic> json) {
    List<String> parseRiskReasons(dynamic val) {
      if (val == null) return [];
      if (val is List) return val.map((e) => e.toString()).toList();
      if (val is String && val.isNotEmpty) {
        try {
          return val.split(',').map((e) => e.trim()).toList();
        } catch (_) {
          return [val];
        }
      }
      return [];
    }

    return ActionModel(
      id: json['id'] ?? 0,
      cluster: json['cluster'] ?? '',
      node: json['node'] ?? '',
      command: json['command'] ?? '',
      reason: json['reason'] ?? '',
      status: json['status'] ?? 'pending',
      riskScore: json['risk_score'] ?? 0,
      riskReasons: parseRiskReasons(json['risk_reasons']),
      dryRunOutput: json['dry_run_output'],
      mode: json['mode'] ?? 'dry_run',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at']) ?? DateTime.now()
          : DateTime.now(),
      output: json['output'],
    );
  }
}
