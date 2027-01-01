import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_ext_findings.dart' show keyB64;
import '../services/api_ext_messages.dart';
import '../services/api_service.dart';
import '../services/notifier.dart';
import '../services/stored_talks.dart';
import '../services/visible.dart';

/// Whether this Sentinel has messages for this phone. `none`: it is older than 2026.12.198; `noRight`: the key of the
/// phone may not read them; `refused`: the account may not.
enum TalksState { unknown, none, noRight, refused, ok }

const channelTalk = 'channel';

/// One name for one conversation: the server writes the key of a finding with a padding.
String talkOf(Object? v) => '$v'.startsWith('f:') ? '$v'.replaceAll('=', '') : '${v ?? ''}';
String findingTalk(String key) => 'f:${keyB64(key)}';

/// The key of the finding of a discussion, '' for the others.
String findingKeyOf(String talk) {
  try {
    return talk.startsWith('f:') ? utf8.decode(base64Url.decode(base64Url.normalize(talk.substring(2)))) : '';
  } catch (_) {
    return '';
  }
}

/// The text as the server stores it: without characters nobody sees.
String cleanText(String s) =>
    s.replaceAll('\r\n', '\n').replaceAll(RegExp('[\r\u2028\u2029]'), '\n').replaceAll(RegExp(r'(?![\n\t])[\p{Cc}\p{Cf}\p{Cs}\p{Co}]', unicode: true), '').trim();

final _mention = RegExp(r'(?<![\w@./-])@([\w.@-]{2,64})', unicode: true);

/// The names written with @ in a text.
Set<String> namedIn(String text) => {for (final m in _mention.allMatches(text)) m[1]!.replaceAll(RegExp(r'[.@-]+$'), '')};

/// The name with @ that is just being written before the cursor.
({int start, String word})? mentionAt(String text, int cursor) {
  if (cursor < 0 || cursor > text.length) return null;
  final m = RegExp(r'(?<![\w@./-])@([\w.-]*)$', unicode: true).firstMatch(text.substring(0, cursor));
  return m == null ? null : (start: m.start, word: m[1]!.toLowerCase());
}

class Message {
  final int id;
  final String author, name, text;
  final bool me, deleted, canDelete;
  final DateTime? at;
  const Message(this.id, this.author, this.name, this.text, this.at, {this.me = false, this.deleted = false, this.canDelete = false});

  static DateTime? _time(Object? v) {
    final s = '${v ?? ''}'.replaceFirst(' ', 'T');
    return DateTime.tryParse(RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(s) ? s : '${s}Z')?.toLocal();
  }

  static Message? of(Object? j) => j is! Map || j['id'] is! int
      ? null
      : Message(j['id'] as int, '${j['author'] ?? ''}', '${j['name'] ?? j['author'] ?? ''}', '${j['text'] ?? ''}', _time(j['at'] ?? j['created_at']),
          me: j['me'] == true, deleted: j['deleted'] == true, canDelete: j['can_delete'] == true || j['can_delete'] == null && j['me'] == true);

  Message get erased => Message(id, author, name, '', at, me: me, deleted: true);
  Map<String, dynamic> toJson() => {'id': id, 'author': author, 'name': name, 'text': text, 'at': at?.toUtc().toIso8601String(), 'me': me, 'deleted': deleted, 'can_delete': canDelete};
}

/// One row of the list of conversations.
class TalkRow {
  final String talk, kind, person, host, detector, _name;
  final bool gone;
  final int unread, read;
  final Message? last;
  TalkRow(Map<String, dynamic> j)
      : talk = talkOf(j['talk']), kind = '${j['kind']}', person = '${j['with'] ?? ''}', _name = '${j['name'] ?? ''}', host = '${j['host'] ?? ''}', detector = '${j['detector'] ?? ''}',
        gone = j['gone'] == true, unread = j['unread'] is int ? j['unread'] as int : 0, read = j['read'] is int ? j['read'] as int : 0, last = Message.of(j['last']);
  String get name => _name.isEmpty ? person : _name;
}

/// Messages between people of one Sentinel. Everything here goes with its sign-in and is never shared with another one.
class Talks extends ChangeNotifier {
  final ApiService api;

  /// A message is sent only to a Sentinel that answers.
  final bool Function() isLive;
  Talks(this.api, this.isLive);

  TalksState state = TalksState.unknown;
  bool get shown => state != TalksState.unknown && state != TalksState.none;
  String me = '';
  int unread = 0, max = 4000, keepDays = 30;

  /// Null until it was read.
  List<TalkRow>? rows;
  List<Map<String, dynamic>> _raw = const [];

  /// Why the last reading failed, for `err_<code>`.
  String? error;

  /// The server has said it since the app was opened; otherwise it is what the phone remembers.
  bool fresh = false;

  final Map<String, Conversation> _open = {};
  late int _era = api.storage.era;
  bool _disposed = false, _stale = true;
  Timer? _soon;

  bool _over(int era) => _disposed || era != api.storage.era;

  Conversation conversation(String talk) => _place(talk, () => Conversation._(this, talk));

  /// A private conversation, also one that nobody has begun yet.
  Conversation withPerson(String login, String name) {
    final known = rows?.where((r) => r.kind == 'private' && r.person == login).firstOrNull;
    return known != null ? conversation(known.talk) : _place('to:$login', () => Conversation._(this, '', to: login, toName: name));
  }

  /// The last used one is at the end.
  Conversation _place(String key, Conversation Function() make) => _open[key] = _open.remove(key) ?? make();

  /// Something is written there and was not sent.
  bool hasDraft(String talk) => _open[talk]?.draft.trim().isNotEmpty ?? false;

  TalkRow? row(String talk) => rows?.where((r) => r.talk == talk).firstOrNull;

  /// The app was left or the connection was lost: what is known may be old.
  void stale() => _stale = true;

  /// With the first good answer of Sentinel; after that only the events ask.
  Future<void> start() async {
    if (_stale) await reload();
  }

  /// The live connection was made, also again: something may have come meanwhile.
  void connected() {
    _stale = true;
    _sayViewing();
    _later();
  }

  void _later() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 400), reload);
  }

  Future<void> reload() async {
    _soon?.cancel();
    await load();
    if (_disposed || !api.storage.hasSignIn) return;
    final era = api.storage.era, gap = _stale, r = await api.talkGet('/api/messages');
    if (_over(era)) return;
    final before = state;
    switch (r.error) {
      case null:
        _stale = false;
        fresh = true;
        state = TalksState.ok;
        _read(r.data);
        unawaited(_save());
      case 'key_right':
        _close(TalksState.noRight);
      case 'forbidden':
        _close(TalksState.refused);
      case 'notfound' || 'denied':
        _close(TalksState.none);
      default:
        _stale = true;
    }
    error = r.error;
    notifyListeners();
    if (state != before) {
      final prefs = await SharedPreferences.getInstance();
      if (_over(era)) return;
      await prefs.setString(api.storage.cacheKey('messages'), state.name);
    }
    if (gap && r.error == null || state == TalksState.noRight && _viewing?.isFinding == true) {
      await _viewing?.load();
      await _viewing?.settle();
    }
  }

  void _close(TalksState s) {
    _stale = false;
    state = s;
    unread = 0;
    rows = null;
    _raw = const [];
  }

  void _read(Map<String, dynamic> d) {
    me = '${d['me'] ?? ''}';
    unread = d['unread'] is int ? d['unread'] as int : 0;
    max = d['max'] is int ? d['max'] as int : 4000;
    keepDays = d['keep_days'] is int ? d['keep_days'] as int : 30;
    _raw = [for (final t in d['talks'] as List? ?? const []) if (t is Map) Map<String, dynamic>.from(t)];
    rows = [for (final t in _raw) TalkRow(t)];
  }

  /// `people_message` of the server: which conversation and what happened, never the text.
  void event(Map<String, dynamic> e) {
    if (state != TalksState.ok) return;
    final talk = talkOf(e['talk']), id = e['id'] is int ? e['id'] as int : 0, c = _open[talk];
    if (e['what'] == 'deleted') c?._erase(id);
    if (e['what'] == 'read') {
      if (c != null && c.read >= id && (row(talk)?.unread ?? 0) == 0) return; // this phone has just said it
      c?._readTo(id);
      Notifier.takeMessages(api.storage, talk);
    }
    if (e['what'] == 'new' && c != null && c == _viewing) c.loadNew();
    _later();
  }

  Conversation? _viewing;
  Conversation? get viewing => _viewing;

  /// The conversation that is on the screen, null when there is none.
  void view(Conversation? c) {
    if (_viewing == c) return;
    _viewing = c;
    _sayViewing();
  }

  void _sayViewing() => api.sayViewing(_viewing == null || _viewing!.talk.isEmpty ? null : _viewing!._wire);

  /// Everybody who can be named or written to.
  List<({String login, String name})> people = const [];
  DateTime _peopleAt = DateTime(0);

  Future<String?> loadPeople() async {
    if (DateTime.now().difference(_peopleAt) < const Duration(minutes: 10)) return null;
    final era = api.storage.era, r = await api.talkGet('/api/messages/people');
    if (_over(era)) return 'offline';
    if (r.error != null) return r.error;
    _peopleAt = DateTime.now();
    people = [for (final p in r.data['people'] as List? ?? const []) if (p is Map && '${p['login'] ?? ''}'.isNotEmpty) (login: '${p['login']}', name: '${p['name'] ?? p['login']}')];
    notifyListeners();
    return null;
  }

  Future<Answer> onDuty() => api.talkGet('/api/messages/duty');

  // ── In the phone ─────────────────────────────────────────────────────────

  /// Once, before anything is asked or saved: otherwise the first answer would replace what was written here.
  Future<void> load() => _loading ??= _load();
  Future<void>? _loading;

  Future<void> _load() async {
    final i = api.storage, era = i.era, name = (await SharedPreferences.getInstance()).getString(i.cacheKey('messages'));
    if (_over(era) || state != TalksState.unknown) return;
    state = TalksState.values.asNameMap()[name] ?? TalksState.unknown;
    final d = shown ? await StoredTalks.load(i) : null;
    if (_over(era)) return;
    if (d != null) {
      if (rows == null && state == TalksState.ok) _read(d);
      for (final c in d['open'] as List? ?? const []) {
        if (c is Map<String, dynamic>) _open.putIfAbsent('${c['key']}', () => Conversation._stored(this, c));
      }
    }
    if (shown) notifyListeners();
  }

  bool _saving = false, _again = false;

  /// The last ten conversations, the last ten discussions and every one with a text that was not sent.
  Future<void> _save() async {
    _again = true;
    if (_saving) return;
    await load();
    if (_saving) return;
    _saving = true;
    while (_again && !_disposed && _era == api.storage.era) {
      _again = false;
      final names = _open.keys.toList().reversed, last = {...names.where((k) => !k.startsWith('f:')).take(10), ...names.where((k) => k.startsWith('f:')).take(10)};
      await StoredTalks.save(api.storage, _era, {
        'me': me, 'unread': unread, 'max': max, 'keep_days': keepDays, 'talks': _raw,
        'open': [for (final MapEntry(key: k, value: c) in _open.entries) if (last.contains(k) && c.messages.isNotEmpty || c.draft.trim().isNotEmpty || c._uncertain != null) c._toJson(k)],
      });
    }
    _saving = false;
  }

  /// Nobody looks at the app.
  void pause() {
    _viewing = null;
    _sayViewing();
    _soon?.cancel();
    stale();
    if (_open.isNotEmpty) _save();
  }

  /// Another account or another Sentinel: nothing of the old one stays, and its open screens can send nothing.
  void forget() {
    _era = api.storage.era;
    _loading = Future.value();
    _soon?.cancel();
    _viewing = null;
    final old = _open.values.toList();
    _open.clear();
    _close(TalksState.unknown);
    me = '';
    fresh = false;
    error = null;
    people = const [];
    _peopleAt = DateTime(0);
    _stale = true;
    for (final c in old) {
      c._end();
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _soon?.cancel();
    super.dispose();
  }
}

/// One conversation, for as long as its Sentinel has the same sign-in ([dead] after that).
class Conversation extends ChangeNotifier {
  final Talks talks;
  final int _era;

  /// Its name at the server, '' while nobody has written yet; the person is then in [to].
  String talk;
  final String to, toName;
  Conversation._(this.talks, this.talk, {this.to = '', this.toName = ''}) : _era = talks.api.storage.era;

  factory Conversation._stored(Talks t, Map<String, dynamic> j) {
    final c = Conversation._(t, '${j['talk']}', to: '${j['to']}', toName: '${j['name']}'), oldest = DateTime.now().subtract(Duration(days: t.keepDays));
    c.messages = [for (final m in j['messages'] as List) if (Message.of(m) case final x? when c.isFinding || (x.at?.isAfter(oldest) ?? false)) x];
    c.read = j['read'] as int;
    c.draft = '${j['draft']}';
    c.prepared = '${j['prepared'] ?? ''}';
    if (j['uncertain'] case final Map u) {
      c._uncertain = (text: '${u['text']}', after: u['after'] as int);
      c.problem = (code: 'unknown', wait: 0);
    }
    return c;
  }

  Map<String, dynamic> _toJson(String key) => {
        'key': key, 'talk': talk, 'to': to, 'name': toName, 'read': read, 'draft': draft,
        if (prepared.isNotEmpty) 'prepared': prepared,
        'messages': messages.skip(max(0, messages.length - 50)).toList(),
        if (_uncertain case final u?) 'uncertain': {'text': u.text, 'after': u.after},
      };

  bool get dead => talks._over(_era);
  bool get isFinding => talk.startsWith('f:');
  bool get isChannel => talk == channelTalk;

  /// A number for a private one, as the server has it.
  Object get _wire => int.tryParse(talk) ?? talk;
  TalkRow? get row => talks.row(talk);

  /// The oldest first.
  List<Message> messages = [];

  /// There are older ones at the server; the newest ones were read since the app was opened.
  bool older = false, loaded = false;
  String? error;
  int read = 0;
  int get _last => messages.isEmpty ? 0 : messages.last.id;

  /// What the person is writing. It goes away only when the server has it.
  String draft = '';

  /// What the application last wrote into [draft].
  String prepared = '';

  /// Puts [text], written by the application, into the draft. What it wrote earlier and nobody has changed gives way;
  /// what the person wrote stays above it.
  void prepare(String text) {
    final own = draft == prepared
        ? ''
        : prepared.isNotEmpty && draft.endsWith('\n$prepared')
            ? draft.substring(0, draft.length - prepared.length - 1)
            : draft;
    draft = own.trim().isEmpty ? text : own.contains(text) ? own : '$own\n$text';
    prepared = text;
  }
  bool sending = false;

  /// Why the last text was not sent, for `msg_e_<code>`.
  ({String code, int wait})? problem;

  /// People named in the last message who are not told about it.
  List<String> untold = const [];

  /// A text that may have been sent: it is looked for among the messages newer than `after` before anything else is sent.
  ({String text, int after})? _uncertain;

  Future<void> _turn = Future.value();
  Future<T> _inTurn<T>(Future<T> Function() body) {
    final r = _turn.then((_) => body());
    _turn = r.then((_) {}, onError: (_) {});
    return r;
  }

  /// The newest ones. False when they could not be read.
  Future<bool> load() => _inTurn(_load);

  /// Only what came after the last one that is known.
  Future<bool> loadNew() => _inTurn(() async {
        if (isFinding || !loaded || messages.isEmpty) return _load(); // `after=0` is no limit for the server
        final r = await talks.api.talkGet('/api/messages/talks/$talk?after=$_last&limit=100');
        if (dead) return false;
        if (r.error == null && r.data['more'] == true) return _load();
        return _took(r, (page) => messages = [...messages, for (final m in page) if (m.id > _last) m]);
      });

  Future<bool> _load() async {
    if (dead || talk.isEmpty) return !dead;
    if (isFinding) {
      final r = await talks.api.talkGet('/api/issues/${talk.substring(2)}/comments');
      if (dead) return false;
      return _took(r, (all) => messages = all..sort((a, b) => a.id - b.id));
    }
    final r = await talks.api.talkGet('/api/messages/talks/$talk?limit=50');
    if (dead) return false;
    return _took(r, (page) {
      // The older ones are read again when somebody wants them: some may have been deleted meanwhile.
      messages = page;
      older = r.data['more'] == true;
    });
  }

  Future<bool> loadOlder() => _inTurn(() async {
        if (messages.isEmpty) return _load();
        final r = await talks.api.talkGet('/api/messages/talks/$talk?before=${messages.first.id}&limit=50');
        if (dead) return false;
        return _took(r, (page) {
          messages = [...page, ...messages];
          older = r.data['more'] == true;
        }, whole: false);
      });

  bool _took(Answer r, void Function(List<Message>) take, {bool whole = true}) {
    error = r.error;
    if (r.error == null) {
      take([for (final m in r.data[isFinding ? 'comments' : 'messages'] as List? ?? const []) if (Message.of(m) case final x?) x]);
      if (r.data['read'] case final int n when n > read) read = n;
      if (isFinding) read = max(read, row?.read ?? 0);
      if (whole) loaded = true;
      talks._save();
    }
    notifyListeners();
    return r.error == null;
  }

  void _erase(int id) {
    messages = [for (final m in messages) m.id == id ? m.erased : m];
    notifyListeners();
  }

  void _readTo(int id) {
    read = max(read, id);
    notifyListeners();
  }

  int _telling = 0;

  /// The newest message is on the screen now.
  Future<void> seen() async {
    final id = _last;
    if (dead || !loaded || talk.isEmpty || talks.state != TalksState.ok || !talks.isLive() || id <= read || id <= _telling || isFinding && row == null) return;
    _telling = id;
    unawaited(Notifier.takeMessages(talks.api.storage, talk));
    final r = await talks.api.sayRead(_wire, id);
    if (dead) return;
    if (r.error != null) {
      _telling = 0;
      return;
    }
    read = max(read, id);
    if (r.data['unread'] case final int n) talks.unread = n;
    talks._raw = [for (final t in talks._raw) talkOf(t['talk']) == talk ? {...t, 'unread': 0, 'read': read} : t];
    talks.rows = [for (final t in talks._raw) TalkRow(t)];
    talks.notifyListeners();
  }

  /// The person leaves the conversation: what they have written stays in the phone.
  void leave() {
    if (!dead && (draft.trim().isNotEmpty || _drafted)) talks._save();
    _drafted = draft.trim().isNotEmpty;
  }

  bool _drafted = false;

  /// After the connection is back: did the uncertain text get there?
  Future<void> settle() async {
    final u = _uncertain;
    if (dead || u == null || sending || !talks.isLive()) return;
    final there = await _isThere();
    if (dead || there == null || sending || _uncertain != u) return;
    if (there) {
      _uncertain = null;
      if (cleanText(draft) == u.text) draft = '';
      problem = null;
    } else {
      problem = (code: 'notsent', wait: 0); // it is looked for once more before the next sending
    }
    unawaited(talks._save());
    notifyListeners();
  }

  /// Sends [raw] once. True when the server has it. Otherwise the text stays in [draft] and [problem] says why.
  Future<bool> send(String raw) async {
    if (sending) return false;
    final text = cleanText(raw);
    if (text.isEmpty) return false;
    draft = raw;
    untold = const [];
    bool no(String code, [int wait = 0]) {
      problem = (code: code, wait: wait);
      return false;
    }

    if (dead) {
      no('other');
      notifyListeners();
      return false;
    }
    sending = true;
    problem = null;
    notifyListeners();
    try {
      if (text.runes.length > talks.max) return no('too_long');
      if (!talks.isLive()) return no(_uncertain == null ? 'notsent' : 'unknown');
      if (_uncertain case final u?) {
        final there = await _isThere();
        if (dead) return no('other');
        if (there == null) return no('unknown');
        _uncertain = null;
        if (there) return u.text == text ? _sent() : no('was_sent');
      }
      // Without the last number it could not be told later whether the message is there.
      if (!loaded && talk.isNotEmpty && !await load()) return dead ? no('other') : no(const {'offline', 'timeout', 'server'}.contains(error) ? 'notsent' : error!);
      if (dead) return no('other');
      final after = _last;
      final Answer r;
      if (talk.isEmpty) {
        r = await talks.api.sendPrivate(to, text);
      } else {
        r = await (isFinding ? talks.api.sendComment(talk.substring(2), text) : talks.api.sendToTalk(talk, text));
      }
      if (dead) return no('other');
      if (r.error == 'unknown') {
        _uncertain = (text: text, after: after);
        final there = await _isThere();
        if (dead) return no('other');
        if (there != true) return no('unknown');
        _uncertain = null;
        return _sent();
      }
      if (const {'key_right', 'forbidden'}.contains(r.error)) talks._later(); // the right was taken away
      if (r.error != null) return no(r.error!, r.wait);
      if (talk.isEmpty) _named(talkOf(r.data['talk']));
      final told = {for (final m in r.data['mentions'] as List? ?? const []) '$m'.toLowerCase()};
      if (talk == channelTalk || isFinding) untold = [for (final n in namedIn(text)) if (!told.contains(n.toLowerCase()) && n.toLowerCase() != talks.me.toLowerCase()) n];
      if (Message.of(r.data['message']) case final m? when loaded && m.id > _last) {
        messages = [...messages, m];
      }
      _sent();
      unawaited(loadNew()); // also what others wrote meanwhile
      return true;
    } finally {
      sending = false;
      if (!dead) unawaited(talks._save());
      notifyListeners();
    }
  }

  bool _sent() {
    draft = '';
    problem = null;
    talks._later();
    return true;
  }

  /// The first message has made the conversation: from now on it has a number.
  void _named(String number) {
    talks._open.remove('to:$to');
    talk = number;
    talks._open[number] = this;
    if (talks._viewing == this) talks._sayViewing();
  }

  /// Whether the uncertain text has got there; null when Sentinel cannot be asked.
  Future<bool?> _isThere() async {
    final u = _uncertain!;
    if (talk.isEmpty) {
      await talks.reload();
      if (dead || talks.error != null) return null;
      final r = talks.rows!.where((r) => r.kind == 'private' && r.person == to).firstOrNull;
      if (r == null) return false;
      _named(r.talk);
    }
    final r = await talks.api.talkGet(isFinding ? '/api/issues/${talk.substring(2)}/comments' : '/api/messages/talks/$talk?after=${u.after}&limit=100');
    if (dead || r.error != null) return null;
    final text = visible(u.text);
    unawaited(loadNew());
    return [for (final m in r.data[isFinding ? 'comments' : 'messages'] as List? ?? const []) Message.of(m)].nonNulls.any((m) => m.id > u.after && m.me && m.text == text);
  }

  /// Null when it is gone, otherwise the code for `msg_e_<code>`.
  Future<String?> delete(Message m) async {
    if (dead) return 'other';
    final r = await (isFinding ? talks.api.deleteComment(m.id) : talks.api.deleteMessage(m.id));
    if (dead) return 'other';
    if (r.error == null && !isFinding) _erase(m.id);
    if (r.error == null && isFinding) messages = [for (final x in messages) if (x.id != m.id) x];
    if (r.error == null) {
      talks._later();
      unawaited(talks._save());
    }
    notifyListeners();
    return r.error;
  }

  /// Its Sentinel has another sign-in: nothing of it may stay on a screen that is still open.
  void _end() {
    messages = [];
    draft = '';
    _uncertain = null;
    problem = (code: 'other', wait: 0);
    notifyListeners();
  }
}
