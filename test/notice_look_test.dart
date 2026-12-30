import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/notice_look.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:sentinel_client/theme/app_theme.dart';

void main() {
  final now = DateTime(2026, 12, 28);
  Notice notice(String title, String text, {String kind = 'high', String host = ''}) => Notice('e', kind, title: title, text: text, key: 'k', host: host, at: now, came: now);

  test('the event, the machine and the details stand apart', () {
    final l = lookOf(
        notice('Changed 1 file: example.conf — web1', 'Kdo tam byl: root z 192.0.2.7\nKdy: 28. 12. 2026 12:44\nKde: /etc/example.d\nBezpečnost — závažnost: vysoká', host: 'web1'), 'Doma', 'cs');
    expect((l.head, l.title, l.line), ('Doma · Vysoké', 'Changed 1 file: example.conf', 'web1'));
    expect(l.html, '<b>web1</b><br><b>Kdo tam byl:</b> root z 192.0.2.7<br><b>Kdy:</b> 28. 12. 2026 12:44<br><b>Kde:</b> /etc/example.d');
    expect(l.color, AppTheme.light.orange);
  });

  test('without a machine of its own the first line of the text is shown', () {
    final l = lookOf(notice('Disk of web1 is full', '\nfirst\nsecond', host: 'web1'), 'Work', 'en');
    expect((l.head, l.title, l.line, l.html), ('Work · High', 'Disk of web1 is full', 'first', 'first<br>second'));
    expect(lookOf(notice('Title', ''), 'Work', 'en').line, '');
  });

  test('a text of an attacker stays a text; addresses and times are no labels', () {
    final l = lookOf(notice('T <b>x</b>', '<a href="http://example.org">Why:</a> now\n12:44 something\nhttp://example.org/a: b\n2001:db8::1: refused\n• Host: a & b'), 'Doma', 'cs');
    expect(l.title, 'T <b>x</b>');
    expect(l.html, '&lt;a href="http://example.org"&gt;Why:&lt;/a&gt; now<br>12:44 something<br>http://example.org/a: b<br>2001:db8::1: refused<br><b>• Host:</b> a &amp; b');
  });

  test('a message between people is shown as it was typed', () {
    final l = lookOf(notice('Eva Malá', 'Note: <b>call</b> me\nseverity: high', kind: 'message'), 'Home', 'en');
    expect((l.head, l.title, l.line, l.color), ('Home · Messages from people', 'Eva Malá', 'Note: <b>call</b> me', AppTheme.light.accent));
    expect(l.html, 'Note: &lt;b&gt;call&lt;/b&gt; me<br>severity: high');
  });

  test('every kind has its words and a colour', () {
    for (final kind in ['critical', 'high', 'medium', 'low', 'info', 'resolved', 'status', 'message']) {
      expect(lookOf(notice('T', 'x', kind: kind), 'Doma', 'cs').head, isNot(contains('nch_')));
    }
    expect(lookOf(notice('T', 'x', kind: 'critical'), 'Doma', 'cs').color, AppTheme.light.red);
  });
}
