import 'dart:io';

final _link = RegExp(r'\b[a-z][a-z0-9+.-]*://[^\s,;)\]]+', caseSensitive: false);
final _mail = RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)*');
final _mac = RegExp(r'(?<![\w:-])(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}(?![\w:-])', caseSensitive: false);
final _ipv4 = RegExp(r'(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?:/\d{1,2})?(?!\.?\d)');
final _colons = RegExp(r'(?<![\w:])[0-9a-f]*:[0-9a-f:.]*:[0-9a-f.]*(?![\w:])', caseSensitive: false);
// Three parts and more, or two with a usual ending: "sshd.service" and "config.yaml" stay.
final _domain = RegExp(r'(?<![\w./-])(?:(?:[a-z0-9-]+\.){2,}[a-z]{2,}|[a-z0-9-]+\.(?:com|org|net|cz|sk|de|eu|uk|io|edu|gov|info|local|lan|home|internal|test))(?![\w-])', caseSensitive: false);
// Written so that the built library holds no path of a home folder: the check of a release looks for one.
final _home = RegExp(r'/(hom[e])/[^/\s,;:]+');

/// A text without what tells whose it is: the [names] (machines, people, Sentinels), links, mail and network
/// addresses, domains and home folders. It cannot know every name, so the person reads it before it leaves.
String redact(String text, Iterable<String> names) {
  var t = text.replaceAll(_link, '[link]').replaceAll(_mail, '[e-mail]').replaceAll(_mac, '[address]').replaceAllMapped(_home, (m) => '/${m[1]}/[user]');
  // The longest first: a short name may be a part of a long one.
  for (final n in names.map((n) => n.trim()).where((n) => n.length > 1).toList()..sort((a, b) => b.length - a.length)) {
    t = t.replaceAll(RegExp('(?<![\\p{L}\\p{N}_-])${RegExp.escape(n)}(?![\\p{L}\\p{N}_-])', caseSensitive: false, unicode: true), '[name]');
  }
  return t
      .replaceAll(_ipv4, '[address]')
      .replaceAllMapped(_colons, (m) => InternetAddress.tryParse(m[0]!) == null ? m[0]! : '[address]')
      .replaceAll(_domain, '[name]');
}
