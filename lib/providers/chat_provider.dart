import 'package:flutter/foundation.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';

class ChatMessage {
  final String role;
  final String text;
  final DateTime timestamp;
  final Map<String, dynamic>? metadata;

  ChatMessage({
    required this.role,
    required this.text,
    required this.timestamp,
    this.metadata,
  });
}

class ChatProvider extends ChangeNotifier {
  final ApiService apiService;

  final List<ChatMessage> _messages = [];
  bool _isWaitingForResponse = false;
  Map<String, dynamic>? _pendingAction;
  Function? _onAutofixTriggered;
  Function? _onActionApprovalTriggered;

  String _t(String key, [List<String> args = const []]) {
    var s = S.tr(apiService.storage.locale, key);
    for (var i = 0; i < args.length; i++) {
      s = s.replaceAll('{$i}', args[i]);
    }
    return s;
  }

  ChatProvider(this.apiService) {
    _setupSocketListeners();
  }

  List<ChatMessage> get messages => _messages;
  bool get isWaitingForResponse => _isWaitingForResponse;
  Map<String, dynamic>? get pendingAction => _pendingAction;

  void setOnAutofixTriggered(Function callback) {
    _onAutofixTriggered = callback;
  }

  void setOnActionApprovalTriggered(Function callback) {
    _onActionApprovalTriggered = callback;
  }

  void _setupSocketListeners() {
    apiService.registerBroadcastAlertHandler((alert) {
      _handleBroadcastAlert(alert);
    });
  }

  void _handleBroadcastAlert(Map<String, dynamic> alert) {
    // Broadcast alerts are handled in the background service notifications
    // We do not show them in the chat
  }

  Future<void> sendMessage(String text) async {
    if (text.isEmpty) return;

    _messages.add(ChatMessage(
      role: 'user',
      text: text,
      timestamp: DateTime.now(),
    ));
    _isWaitingForResponse = true;
    notifyListeners();

    try {
      final response = await apiService.executeCommand(text);

      _isWaitingForResponse = false;
      notifyListeners();

      await _handleResponse(text, response);
    } catch (e) {
      _messages.add(ChatMessage(
        role: 'sentinel',
        text: _t('chat_error', ['$e']),
        timestamp: DateTime.now(),
      ));
      _isWaitingForResponse = false;
      notifyListeners();
    }
  }

  Future<void> _handleResponse(String command, Map<String, dynamic> response) async {
    if (response.containsKey('error')) {
      _messages.add(ChatMessage(
        role: 'sentinel',
        text: '❌ ${response['error']}',
        timestamp: DateTime.now(),
      ));
      notifyListeners();
      return;
    }

    final reply = response['reply'] ?? _t('resp_none');
    final replyStr = reply is String ? reply : reply.toString();

    if (command.startsWith('autofix_text')) {
      final parsed = apiService.parseAutofixResponse(replyStr);
      if (parsed != null) {
        _messages.add(ChatMessage(
          role: 'sentinel',
          text: _t('chat_fix_proposal', ['${parsed['description']}']),
          timestamp: DateTime.now(),
          metadata: parsed,
        ));
        _onAutofixTriggered?.call(parsed);
      } else {
        _messages.add(ChatMessage(
          role: 'sentinel',
          text: apiService.stripHtmlTokens(replyStr),
          timestamp: DateTime.now(),
        ));
      }
    } else if (command.startsWith('approve')) {
      final parsed = apiService.parseActionApprovalResponse(response);
      if (parsed != null && parsed['confirm_required'] == true) {
        _pendingAction = parsed;
        _messages.add(ChatMessage(
          role: 'sentinel',
          text: _t('chat_confirm_needed', ['${parsed['command']}']),
          timestamp: DateTime.now(),
          metadata: parsed,
        ));
        _onActionApprovalTriggered?.call(parsed);
      } else {
        _messages.add(ChatMessage(
          role: 'sentinel',
          text: apiService.stripHtmlTokens(replyStr),
          timestamp: DateTime.now(),
        ));
      }
    } else if (command == 'status' || command == 'stav') {
      _handleStatusResponse(replyStr);
    } else if (command == 'sys') {
      _messages.add(ChatMessage(
        role: 'sentinel',
        text: apiService.stripHtmlTokens(replyStr),
        timestamp: DateTime.now(),
      ));
    } else if (command == 'pending') {
      _messages.add(ChatMessage(
        role: 'sentinel',
        text: apiService.stripHtmlTokens(replyStr),
        timestamp: DateTime.now(),
      ));
    } else {
      _messages.add(ChatMessage(
        role: 'sentinel',
        text: apiService.stripHtmlTokens(replyStr),
        timestamp: DateTime.now(),
      ));
    }

    notifyListeners();
  }

  void _handleStatusResponse(String htmlReply) {
    final stripped = apiService.stripHtmlTokens(htmlReply);
    _messages.add(ChatMessage(
      role: 'sentinel',
      text: _t('chat_system_status', [stripped]),
      timestamp: DateTime.now(),
    ));
  }

  Future<void> approveAction(int actionId) async {
    await sendMessage('approve $actionId');
  }

  Future<void> confirmApproveAction(int actionId) async {
    await sendMessage('confirm_approve $actionId');
  }

  Future<void> rejectAction(int actionId) async {
    await sendMessage('reject $actionId');
  }

  Future<void> deleteIssue(String keyBase64) async {
    await sendMessage('delete_key $keyBase64');
  }

  Future<void> ignoreIssue(String keyBase64) async {
    await sendMessage('ignore_key $keyBase64');
  }

  void clearMessages() {
    _messages.clear();
    notifyListeners();
  }
}
