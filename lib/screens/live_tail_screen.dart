import 'dart:async';
import '../l10n/tr_extension.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../theme/app_theme.dart';

class LiveTailScreen extends StatefulWidget {
  final String filename;

  const LiveTailScreen({super.key, required this.filename});

  @override
  State<LiveTailScreen> createState() => _LiveTailScreenState();
}

class _LiveTailScreenState extends State<LiveTailScreen> {
  final List<String> _lines = [];
  final ScrollController _scrollCtrl = ScrollController();
  final TextEditingController _filterCtrl = TextEditingController();
  bool _autoScroll = true;
  bool _connected = false;
  String _statusKey = 'status_connecting';
  String _filterText = '';
  StreamSubscription? _sub;
  http.Client? _client;

  static const int _maxLines = 2000;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _client?.close();
    _scrollCtrl.dispose();
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final api = context.read<SentinelProvider>().apiService;
    final url = Uri.parse('${api.storage.url}/api/logs/tail/${Uri.encodeComponent(widget.filename)}');

    _client = http.Client();
    try {
      final request = http.Request('GET', url);
      request.headers.addAll(api.storage.url.isNotEmpty ? _buildHeaders(api) : {});

      final response = await _client!.send(request);

      if (!mounted) return;
      setState(() { _connected = true; _statusKey = 'status_connecting'; });

      _sub = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
        (line) {
          if (!mounted) return;
          if (line.startsWith('data:')) {
            final data = line.substring(5).trim();
            if (data.isEmpty) return;
            try {
              final json = jsonDecode(data);
              final text = json['line'] as String? ?? data;
              if (text.isNotEmpty) _addLine(text);
            } catch (_) {
              _addLine(data);
            }
          }
        },
        onDone: () {
          if (mounted) setState(() { _connected = false; _statusKey = 'status_conn_closed'; });
        },
        onError: (e) {
          if (mounted) setState(() { _connected = false; _statusKey = 'snack_error'; });
        },
      );
    } catch (e) {
      if (mounted) setState(() { _connected = false; _statusKey = 'snack_error'; });
    }
  }

  Map<String, String> _buildHeaders(dynamic api) {
    if (api.storage == null) return {};
    final h = <String, String>{
      'Authorization': 'Basic ${base64Encode(utf8.encode('${api.storage.username}:${api.storage.password}'))}',
      'X-Requested-With': 'XMLHttpRequest',
    };
    // The user's key (if set); previously a hard-coded invalid key was here,
    // which made the server reject the login.
    if (api.storage.apiKey.isNotEmpty) h['X-API-Key'] = api.storage.apiKey;
    return h;
  }

  void _addLine(String line) {
    setState(() {
      _lines.add(line);
      if (_lines.length > _maxLines) _lines.removeAt(0);
    });
    if (_autoScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 100),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  Color _lineColor(String line) {
    final lower = line.toLowerCase();
    if (lower.contains('error') || lower.contains('critical') || lower.contains('fatal')) {
      return const Color(0xffff6b6b);
    }
    if (lower.contains('warn')) return const Color(0xffffc107);
    if (lower.contains('info')) return const Color(0xff74b9ff);
    return Colors.white70;
  }

  List<String> get _filtered {
    if (_filterText.isEmpty) return _lines;
    final q = _filterText.toLowerCase();
    return _lines.where((l) => l.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: AppTheme.bg,
        elevation: 0,
        title: Row(
          children: [
            Icon(Icons.podcasts_rounded, color: _connected ? Colors.green : Colors.red, size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                widget.filename,
                style: const TextStyle(fontSize: 12, color: Colors.white70, fontFamily: 'monospace'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 18, color: Colors.grey),
            tooltip: context.tr('tip_delete'),
            onPressed: () => setState(() => _lines.clear()),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: AppTheme.bg,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _filterCtrl,
                    onChanged: (v) => setState(() => _filterText = v),
                    style: const TextStyle(fontSize: 12, color: Colors.white, fontFamily: 'monospace'),
                    decoration: InputDecoration(
                      hintText: context.tr('hint_filter'),
                      hintStyle: const TextStyle(color: Colors.grey, fontSize: 12),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Checkbox(
                      value: _autoScroll,
                      onChanged: (v) => setState(() => _autoScroll = v ?? true),
                      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppTheme.accent : null),
                      side: const BorderSide(color: Colors.grey),
                    ),
                    Text(context.tr('lbl_auto_scroll'), style: TextStyle(color: Colors.grey, fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(context.tr(_statusKey), style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(8),
                    itemCount: filtered.length,
                    itemBuilder: (ctx, i) {
                      final line = filtered[i];
                      return Text(
                        line,
                        style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: _lineColor(line), height: 1.4),
                      );
                    },
                  ),
          ),
          Container(
            color: AppTheme.bg,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Icon(Icons.circle, size: 8, color: _connected ? Colors.green : Colors.red),
                const SizedBox(width: 6),
                Text(context.tr(_statusKey), style: const TextStyle(color: Colors.grey, fontSize: 11)),
                const Spacer(),
                Text('${filtered.length} ${context.tr('lbl_lines')}', style: const TextStyle(color: Colors.grey, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
