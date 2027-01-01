// The detail of a finding: long lists of files, settling, snoozing, the way in from the history and from a notification.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/investigate_screens.dart';
import 'package:sentinel_client/screens/issue_history_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/widgets/finding_bits.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';
import 'package:sentinel_client/widgets/look.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

final _path = '/api/issues/${keyB64('k')}';
Map<String, Object?> _finding([Map<String, Object?> more = const {}]) => {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'disk full', 'status': 'active', ...more};

FakeServer _server({Map<String, Object?> issue = const {}, List<Object> events = const []}) => FakeServer()
  ..answers['GET $_path/detail'] = {'issue': _finding(issue), 'events': events}
  ..answers['GET /api/v1/issues'] = {'issues': issues(['k'])};

/// A page with the way to the detail, so that it can go back.
Widget _door({bool readOnly = false}) => Builder(
    builder: (c) => TextButton(child: const Text('open'), onPressed: () {
          final s = c.read<SentinelProvider>();
          openIn(c, s, FindingScreen(s, 'k', readOnly: readOnly));
        }));

Future<void> _tap(WidgetTester t, String text) async {
  await t.tap(find.text(text));
  await settle(t);
}

void main() {
  test('the common beginning of paths', () {
    expect(commonFolder(['/srv/data/a/x', '/srv/data/b']), '/srv/data/');
    expect(commonFolder(['/srv/data/x', '/srv/database/x']), '/srv/');
    expect(commonFolder(['/srv/a', '/srv/a/b']), '/srv/');
    expect(commonFolder(['/srv/a/', '/srv/a/']), '/srv/');
    for (final none in [['/srv/a'], ['/srv/a', '/opt/a'], ['/srv/a', 'b'], ['/', '/srv'], <String>[]]) {
      expect(commonFolder(none), '', reason: '$none');
    }
  });

  test('only words of a person are a note', () {
    expect(resolutionNote({'resolve_reason': 'manual:disk replaced'}), 'disk replaced');
    for (final r in ['manual', 'manual:', 'stale_auto', null]) {
      expect(resolutionNote({'resolve_reason': r}), '', reason: '$r');
    }
  });

  testWidgets('many paths: the folder once, five rows, the ends seen, a tap shows the whole path', (t) async {
    final long = '/export/shared/projects/${'deep-folder/' * 12}tool-1';
    final f = _server(issue: {'view': {'title': 'Files', 'advice': 'Mount it with nosuid.', 'more': 2, 'items_title': 'Files found',
      'items': [{'name': long, 'note': 'owner root'}, for (var i = 2; i <= 15; i++) {'name': '/export/shared/projects/tool-$i', 'note': 'owner root'}]}});
    for (final scale in [1.0, 2.0]) {
      await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
        t.view.physicalSize = const Size(390, 5000);
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await settle(t);
        expect(find.text('in /export/shared/projects/'), findsOneWidget);
        expect(find.byType(FindingItem), findsNWidgets(5));
        expect(find.text('tool-2'), findsOneWidget);
        final row = t.widget<Text>(find.descendant(of: find.byType(FindingItem).first, matching: find.textContaining('…')));
        expect(row.data, endsWith('tool-1'));
        expect(row.semanticsLabel, isNot(contains('…')));
        expect(t.getTopLeft(find.text('Mount it with nosuid.')).dy, lessThan(t.getTopLeft(find.text('Files found')).dy));
        await t.tap(find.byType(FindingItem).first);
        await settle(t);
        expect(find.text(long), findsOneWidget);
        expect(find.text('The machine did not list 2 more'), findsNothing);
        await _tap(t, 'Show 10 more');
        expect(find.text('tool-15'), findsOneWidget);
        expect(find.text('The machine did not list 2 more'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });

  testWidgets('a sentence in the list is not shortened', (t) async {
    final sentence = 'the service has a new line ${'and another one ' * 8}'.trim();
    await scenario(t, _server(issue: {'view': {'title': 'T', 'items': [{'name': sentence, 'note': ''}]}}), Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      t.view.physicalSize = const Size(390, 1600);
      await settle(t);
      expect(find.text(sentence), findsOneWidget);
    });
  });

  for (final (button, what) in [('Resolve', 'resolve'), ('Ignore', 'ignore')]) {
    testWidgets('$button in the detail: one tap, back at once, can be taken back', (t) async {
      final f = _server()..answers['POST $_path/$what'] = {'status': 'ok'};
      await scenario(t, f, _door(), (hub) async {
        await _tap(t, 'open');
        await _tap(t, button);
        expect(find.byType(FindingScreen), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(hub.current!.isHidden('k'), isTrue);
        await _tap(t, 'Undo');
        await t.pump(const Duration(seconds: 8));
        expect(f.count('POST $_path/$what'), 0);
        expect(hub.current!.isHidden('k'), isFalse);

        await _tap(t, 'open');
        await _tap(t, button);
        await t.pump(const Duration(seconds: 6));
        await settle(t);
        expect(f.count('POST $_path/$what'), 1);
      });
    });
  }

  testWidgets('Resolve with a note is in the menu and sends the note', (t) async {
    final f = _server()..answers['POST $_path/resolve'] = {'status': 'ok'};
    await scenario(t, f, _door(), (hub) async {
      await _tap(t, 'open');
      await _tap(t, 'More');
      await _tap(t, 'Resolve with a note');
      await t.enterText(find.byType(TextField), 'disk replaced');
      await _tap(t, 'Resolved');
      expect(f.bodyOf('POST $_path/resolve'), {'note': 'disk replaced'});
      expect(find.byType(FindingScreen), findsNothing);
    });
  });

  testWidgets('Snooze goes back, says until when and can be taken back; the menu follows the state', (t) async {
    final f = _server()
      ..answers['POST /api/issues/snooze'] = {'status': 'ok'}
      ..answers['POST /api/issues/unsnooze'] = {'status': 'ok'};
    await scenario(t, f, _door(), (hub) async {
      Future<void> snooze() async {
        await _tap(t, 'open');
        await _tap(t, 'More');
        expect(find.text('Cancel the snooze'), findsNothing);
        f.answers['GET /api/v1/issues'] = {'issues': []}; // the server leaves a snoozed one out
        await _tap(t, 'Snooze');
        await _tap(t, '4 hours');
      }

      await t.runAsync(() => hub.current!.refreshIssues());
      await settle(t);
      await snooze();
      expect(find.byType(FindingScreen), findsNothing);
      expect(find.textContaining('sentinel.example.org: Snoozed until '), findsOneWidget);
      f.answers['GET /api/v1/issues'] = {'issues': issues(['k'])};
      await _tap(t, 'Undo');
      expect(f.count('POST /api/issues/unsnooze'), 1);
      expect(find.textContaining('Taken back'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
      await settle(t);

      await snooze();
      await _tap(t, 'open');
      expect(find.textContaining('Snoozed until '), findsWidgets);
      await _tap(t, 'More');
      expect(find.text('Snooze'), findsNothing);
      await _tap(t, 'Cancel the snooze');
      expect(f.count('POST /api/issues/unsnooze'), 2);
      await t.pump(const Duration(seconds: 6));
      await settle(t);
      expect(find.textContaining('Snoozed until '), findsNothing);
    });
  });

  testWidgets('a refused snooze stays in the detail and says so', (t) async {
    await scenario(t, _server()..answers['POST /api/issues/snooze'] = 403, _door(), (hub) async {
      await _tap(t, 'open');
      await _tap(t, 'More');
      await _tap(t, 'Snooze');
      await _tap(t, '1 hour');
      expect(find.byType(FindingScreen), findsOneWidget);
      expect(find.textContaining('Snoozed until'), findsNothing);
      expect(find.textContaining('Your role may not'), findsOneWidget);
    });
  });

  testWidgets('snoozed elsewhere: the list leaves it out, so the snooze can be cancelled', (t) async {
    await scenario(t, _server()..answers['GET /api/v1/issues'] = {'issues': []}, _door(), (hub) async {
      await t.runAsync(() => hub.current!.refreshIssues());
      await _tap(t, 'open');
      await _tap(t, 'More');
      expect(find.text('Cancel the snooze'), findsOneWidget);
    });
  });

  testWidgets('taken over: said below the title, the menu offers only the way back; copying is confirmed', (t) async {
    final f = _server(issue: {'status': 'acknowledged'}, events: [{'ts': '2026-12-27T10:00:00+00:00', 'typ': 'ack', 'by': 'alice'}]);
    String? copied;
    await scenario(t, f, _door(), (hub) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.setData') copied = '${(c.arguments as Map)['text']}';
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await _tap(t, 'open');
      expect(find.text('Taken over: alice'), findsOneWidget);
      await _tap(t, 'More');
      expect(find.text('Take over'), findsNothing);
      expect(find.text('Cancel the takeover'), findsOneWidget);
      double y(String s) => t.getTopLeft(find.text(s)).dy;
      expect(y('Remind later'), lessThan(t.getTopLeft(find.byType(Divider).last).dy));
      expect(y('Resolve with a note'), greaterThan(t.getTopLeft(find.byType(Divider).last).dy));
      await _tap(t, 'Copy the text');
      expect(copied, 'web1: disk full');
      expect(find.text('Copied to clipboard.'), findsOneWidget);
      await _tap(t, 'More');
      await _tap(t, 'Copy the link');
      expect(copied, '$server/#issue/${keyB64('k')}');
    });
  });

  testWidgets('a row of the history opens the finding; of a resolved one what is known, without buttons', (t) async {
    final f = _server();
    f.answers['GET /api/issues/history'] = {'count': 2, 'items': [
      {'key': 'k', 'issue_status': 'active', 'host': 'web1', 'last_line': 'disk full', 'last_seen': '2026-12-27T10:00:00+00:00'},
      {'key': 'old', 'issue_status': 'resolved', 'host': 'web2', 'channel_type': 'infra', 'last_line': 'fan stopped', 'view': {'title': 'The fan has stopped'},
        'last_seen': '2026-12-20T10:00:00+00:00', 'resolved_at': '2026-12-20T11:00:00+00:00', 'resolve_reason': 'manual:fan replaced', 'resolved_by': 'alice'},
    ]};
    f.answers['GET /api/issues/${keyB64('old')}/detail'] = {'issue': null, 'events': [
      {'ts': '2026-12-20T11:00:00+00:00', 'typ': 'resolved'}, {'ts': '2026-12-20T09:00:00+00:00', 'typ': 'opened_before', 'text': 'fan stopped'},
    ]};
    await scenario(t, f, const IssueHistoryScreen(), (hub) async {
      await settle(t);
      expect(find.text('Note: fan replaced'), findsOneWidget);
      await _tap(t, 'The fan has stopped');
      expect(find.byType(FindingScreen), findsOneWidget);
      expect(find.text('web2'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^Resolved .*2026.* · alice\nNote: fan replaced$')), findsOneWidget);
      expect(find.text('More'), findsNothing);
      expect(find.text('Similar earlier findings'), findsNothing);
      await _tap(t, 'Original text and timeline');
      expect(find.text('Opened before'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pageBack();
      await settle(t);
      await _tap(t, 'disk full');
      expect(find.widgetWithText(FilledButton, 'Resolve'), findsOneWidget);
    });
  });

  testWidgets('similar findings come without a key: nothing to tap', (t) async {
    final f = FakeServer()..answers['GET $_path/similar'] = {'similar': [{'id': 1, 'host': 'web2', 'last_line': 'disk full', 'resolved_at': '2026-12-20T11:00:00+00:00'}]};
    await scenario(t, f, const SimilarScreen('k'), (hub) async {
      await settle(t);
      expect(t.widget<ListRow>(find.widgetWithText(ListRow, 'disk full')).onTap, isNull);
    });
  });

  testWidgets('from a notification: without a connection one line says why there are no buttons', (t) async {
    const line = 'Without a connection the finding can only be read.';
    final f = _server();
    await scenario(t, f, _door(readOnly: true), (hub) async {
      await _tap(t, 'open');
      expect(find.text(line), findsNothing);
      await t.pageBack();
      await settle(t);
      f.answers['GET $_path/detail'] = (http.Request r) async => throw const SocketException('Connection refused');
      await _tap(t, 'open');
      expect(find.text('State stored in the phone'), findsOneWidget);
      expect(find.text(line), findsOneWidget);
      for (final b in [FilledButton, OutlinedButton]) {
        expect(find.descendant(of: find.byType(FindingScreen), matching: find.byType(b)), findsNothing);
      }
    });
  });

  test('taken over and assigned are two different words', () {
    expect([S.tr('cs', 'ev_ack'), S.tr('cs', 'fi_take'), S.tr('cs', 'fi_read_only')], ['Převzato', 'Přiřadit mně', 'Bez spojení se nález jen čte.']);
    expect([for (final n in [1, 3, 10]) S.count('cs', 'fi_show_more', n)], ['Zobrazit další 1', 'Zobrazit další 3', 'Zobrazit dalších 10']);
  });
}
