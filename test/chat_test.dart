// The chat only asks: an order never leaves the phone.
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/providers/chat_provider.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('orders are recognised, questions are not', () {
    for (final t in ['approve 5', 'rejected connections in nginx', 'confirm_approve 5', 'reject 5', ' APPROVE\t5', 'approve\u001c5', 'save_action abc web1', 'autofix_text disk full',
        'delete_all_issues', 'delete_key abc', 'ignore_key abc', 'unignore_key abc', 'Clear File', 'clear  file']) {
      expect(isChatOrder(t), isTrue, reason: t);
    }
    for (final t in ['', 'status', 'sys', 'pending', 'who approved it?', 'were connections rejected?', 'clear file cache how?', 'how do I delete_key?']) {
      expect(isChatOrder(t), isFalse, reason: t);
    }
  });

  test('an order is answered in the app, a question goes to the server', () async {
    final f = FakeServer();
    f.answers['POST /api/chat'] = {'reply': "<button onclick='x()'>Run</button> <b>yes</b>", 'confirm_required': true};
    final chat = ChatProvider(await api(apiKey: 'k'));
    await f.run(() => chat.sendMessage('approve 5'));
    expect(f.seen, isEmpty);
    expect(chat.messages.last.text, contains('only on the web'));
    await f.run(() => chat.sendMessage('is it up?'));
    expect(f.bodyOf('POST /api/chat'), {'message': 'is it up?'});
    expect(chat.messages.last.text, 'yes');
    f.answers['POST /api/chat'] = 403;
    await f.run(() => chat.sendMessage('and now?'));
    expect(chat.messages.last.role, 'error');
    expect(chat.isWaitingForResponse, isFalse);
  });

  test('the answer comes without the heading and the buttons of the web, with its lines', () {
    final a = chatAnswer("<b>🤖 Sentinel (13.04s):</b><br>First line.<br><br><b>Second</b> &lt;b&gt; &amp;amp;"
        "<div style='margin-top:6px;'><span data-i18n='sv_helped_q'>Helped?</span> <button onclick='x'>👍</button><button>👎</button></div>");
    expect(a.text, 'First line.\n\nSecond <b> &amp;');
    expect(a.took, '13 s');
    expect(chatAnswer('plain'), (text: 'plain', took: ''));
  });
}
