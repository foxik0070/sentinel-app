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

  /// The readable sentence in the language of the app; `lastLine` stays as the agent sent it.
  final String text;

  /// The short title made by the server; empty from an older one.
  final String viewTitle;

  /// The kind of the problem, the same on every machine, and its name; empty = the finding stands alone.
  final String group, groupTitle;
  final String severity;
  final String firstSeen;
  final String detector;
  final String plugin;
  final int count;

  /// Who took it over; empty = nobody.
  final String acknowledgedBy;
  final String snoozedUntil;

  /// The list of the web it belongs to: rt, root, security, agent, infra.
  final String area;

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
    this.text = '',
    this.viewTitle = '',
    this.group = '',
    this.groupTitle = '',
    required this.severity,
    this.firstSeen = '',
    this.detector = '',
    this.plugin = '',
    this.count = 1,
    this.acknowledgedBy = '',
    this.snoozedUntil = '',
    this.area = 'infra',
  });

  String get sentence => text.trim().isEmpty ? lastLine : text;

  /// What a list shows.
  late final String title = viewTitle.isEmpty ? headline(sentence) : viewTitle;

  /// The first sentence of a long text, shortened at a word.
  static String headline(String text) {
    var t = text.trim().split(RegExp(r'\n| \| ')).first;
    final end = RegExp(r'[.!?](?= +[A-ZÁČĎÉĚÍŇÓŘŠŤÚŮÝŽ])').firstMatch(t);
    if (end != null) t = t.substring(0, end.end);
    t = t.replaceAll(RegExp(r'\s+'), ' ');
    if (t.length <= 90) return t;
    final cut = t.lastIndexOf(' ', 89);
    return '${t.substring(0, cut > 40 ? cut : 89).replaceAll(RegExp(r'[\s,;:(]+$'), '')}…';
  }

  /// The agent's note about its proposals: the list says the same in its first row.
  bool get isProposalNote => plugin == 'agent_reaction_pending';

  bool get isAcknowledged => status == 'acknowledged' || acknowledgedBy.isNotEmpty;
  bool get isSnoozed => DateTime.tryParse(snoozedUntil)?.isAfter(DateTime.now()) ?? false;

  /// The severity stored with the finding. The plain `severity` field of the list is only a guess from
  /// the channel (CRITICAL for security and root), so it is used in the same way as by the server:
  /// nothing stored = critical only by the status, otherwise high for these two channels.
  static String _severityOf(Map<String, dynamic> json) {
    final stored = '${json['db_severity'] ?? ''}'.toLowerCase();
    if (const {'critical', 'high', 'medium', 'low'}.contains(stored)) return stored;
    if ('${json['status'] ?? ''}'.toUpperCase() == 'CRITICAL') return 'critical';
    if (const {'security', 'root'}.contains('${json['channel_type'] ?? ''}'.toLowerCase())) return 'high';
    return '${json['severity'] ?? 'warning'}'.toLowerCase();
  }

  /// A server that does not name the list yet.
  static String _areaOf(String channel) => const {'rt', 'root', 'security', 'agent'}.contains(channel) ? channel : 'infra';

  factory IssueModel.fromJson(Map<String, dynamic> json) {
    return IssueModel(
      key: json['key'] as String? ?? '',
      status: json['status'] as String? ?? '',
      channelType: json['channel_type'] as String? ?? 'general',
      lastSeen: json['last_seen'] as String? ?? '',
      missingCount: json['missing_count'] as int? ?? 0,
      host: json['host'] as String? ?? 'Unknown',
      cluster: json['cluster'] as String? ?? 'UNKNOWN',
      logFile: json['log_file'] as String? ?? '',
      lastLine: json['last_line'] as String? ?? '',
      text: json['text'] as String? ?? '',
      viewTitle: json['view'] is Map ? '${json['view']['title'] ?? ''}' : '',
      group: json['view'] is Map ? '${json['view']['group'] ?? ''}' : '',
      groupTitle: json['view'] is Map ? '${json['view']['group_title'] ?? ''}' : '',
      severity: _severityOf(json),
      firstSeen: json['first_seen'] as String? ?? '',
      plugin: json['plugin_name'] as String? ?? '',
      detector: (json['detector'] ?? json['plugin_name'] ?? '') as String,
      count: json['occurrence_count'] as int? ?? 1,
      acknowledgedBy: json['acknowledged_by'] as String? ?? '',
      snoozedUntil: json['snoozed_until'] as String? ?? '',
      area: json['seznam'] as String? ?? _areaOf('${json['channel_type'] ?? ''}'.toLowerCase()),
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
    'text': text,
    if (viewTitle.isNotEmpty) 'view': {'title': viewTitle, 'group': group, 'group_title': groupTitle},
    'severity': severity,
    'db_severity': severity,
    'first_seen': firstSeen,
    'detector': detector,
    'plugin_name': plugin,
    'occurrence_count': count,
    'acknowledged_by': acknowledgedBy,
    'snoozed_until': snoozedUntil,
    'seznam': area,
  };
}
