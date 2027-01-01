import 'package:flutter/foundation.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';

class ChatMessage {
  final String role;
  final String text;
  final DateTime timestamp;

  /// How long the answer took, "13 s"; empty for the others.
  final String took;

  ChatMessage({
    required this.role,
    required this.text,
    required this.timestamp,
    this.took = '',
  });
}

/// The answer without the frame the web needs: the heading "Sentinel (13.04s):" and the buttons under it.
({String text, String took}) chatAnswer(String html) {
  final head = RegExp(r'^\s*<b>[^<]*Sentinel \((\d+(?:\.\d+)?)s\)[^<]*</b>\s*(?:<br\s*/?>)?').firstMatch(html);
  var body = head == null ? html : html.substring(head.end);
  body = body.replaceFirst(RegExp(r"<div[^>]*>\s*<span[^>]*data-i18n='sv_helped_q'.*$", dotAll: true), '');
  body = body
      .replaceAll(RegExp(r'<br\s*/?>|</(?:p|div|li|tr|h\d)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<button.*?</button>', dotAll: true), '')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return (text: body.trim(), took: head == null ? '' : '${double.parse(head[1]!).round()} s');
}

/// Words the chat of the server takes as an order, not as a question (routes/chat.py). The app does not send them:
/// from the chat nothing may be started or changed.
bool isChatOrder(String text) {
  final words = text.toLowerCase().split(RegExp(r'[\s\x00-\x1f\x85]+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return false;
  const orders = {'save_action', 'autofix_text', 'delete_all_issues', 'delete_key', 'ignore_key', 'unignore_key'};
  // The server takes every text beginning with these as an order, also "rejected ...".
  return words.first.startsWith(RegExp('approve|reject|confirm_approve')) || orders.contains(words.first) || words.join(' ') == 'clear file';
}

/// Questions and answers with the AI of one Sentinel.
class ChatProvider extends ChangeNotifier {
  final ApiService apiService;

  final List<ChatMessage> _messages = [];
  bool _isWaitingForResponse = false;

  ChatProvider(this.apiService);

  List<ChatMessage> get messages => _messages;
  bool get isWaitingForResponse => _isWaitingForResponse;

  String _t(String key) => S.tr(apiService.storage.locale, key);

  void _add(String role, String text, {String took = ''}) =>
      _messages.add(ChatMessage(role: role, text: text, timestamp: DateTime.now(), took: took));

  int _talk = 0;

  /// The Sentinel or the person has changed; an answer that is on the way belongs to nobody.
  void clear() {
    _talk++;
    _messages.clear();
    _isWaitingForResponse = false;
    notifyListeners();
  }

  Future<void> sendMessage(String text) async {
    if (text.isEmpty) return;
    _add('user', text);
    if (isChatOrder(text)) {
      _add('sentinel', _t('chat_web_only'));
      notifyListeners();
      return;
    }
    _isWaitingForResponse = true;
    notifyListeners();
    final talk = _talk, r = await apiService.sendChatMessage(text);
    if (talk != _talk) return;
    _isWaitingForResponse = false;
    if (r['error'] != null) {
      _add('error', '${r['error']}');
    } else {
      final a = chatAnswer('${r['reply'] ?? _t('resp_none')}');
      _add('sentinel', a.text, took: a.took);
    }
    notifyListeners();
  }
}
