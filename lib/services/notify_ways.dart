/// The person's own table of notifications as `/api/me/notify` returned it. The rules are those of the web.
typedef WayChoice = ({String main, String backup});

class NotifyWays {
  final Map<String, dynamic> settings;
  NotifyWays(this.settings);

  /// Messages about no single kind: always one way, without a backup.
  static const long = ['digest', 'reports'];

  /// Older than the table: a kind without a choice goes all of these that are on.
  static const _old = ['ha', 'email'];

  Map<String, dynamic> get _options => settings['options'] as Map<String, dynamic>? ?? const {};
  List<String> get categories => [for (final c in _options['categories'] as List? ?? const []) '$c'];

  /// The ways that are switched on and set up on the web; only these can be chosen.
  List<String> get on => [for (final w in _options['way_list'] as List? ?? const []) if ((w as Map)['ready'] == true) '${w['id']}'];

  String name(String way) => '${(_options['way_list'] as List? ?? const []).where((w) => (w as Map)['id'] == way).firstOrNull?['name'] ?? way}';

  /// What really happens with a kind now.
  ({List<String> mains, String backup}) now(String kind) {
    final r = (settings['routes'] as Map?)?[kind] as Map?, on = this.on;
    if (long.contains(kind)) return (mains: [r?['main'], 'email', ...on].where(on.contains).cast<String>().take(1).toList(), backup: '');
    if (r == null) {
      final old = on.where(_old.contains).toList();
      return (mains: old.isEmpty ? on.take(1).toList() : old, backup: '');
    }
    return (mains: [if (on.contains(r['main'])) '${r['main']}'], backup: on.contains(r['backup']) ? '${r['backup']}' : '');
  }

  /// The whole settings with one changed line: the server saves what it gets as a whole.
  Map<String, Object?> withRoute(String kind, WayChoice c) => {
        for (final e in settings.entries) if (e.key != 'options') e.key: e.value,
        'routes': {...?settings['routes'] as Map?, kind: {'main': c.main, 'backup': c.backup}},
      };
}
