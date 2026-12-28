import 'dart:async';
import '../l10n/tr_extension.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/api_http.dart' show ApiGate;
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../services/visible.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';

class LiveTailScreen extends StatefulWidget {
  final String filename;

  const LiveTailScreen({super.key, required this.filename});

  @override
  State<LiveTailScreen> createState() => _LiveTailScreenState();
}

class _LiveTailScreenState extends State<LiveTailScreen> with WidgetsBindingObserver {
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
    WidgetsBinding.instance.addObserver(this);
    _connect();
  }

  // Only while somebody looks at it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _sub?.cancel();
      _client?.close();
      _client = null;
    } else if (state == AppLifecycleState.resumed && _client == null) {
      _connect();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _client?.close();
    _scrollCtrl.dispose();
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final api = context.read<SentinelProvider>().apiService;
    final url = Uri.parse('${api.storage.url}/api/logs/tail/${Uri.encodeComponent(widget.filename)}');

    final byPassword = api.storage.apiKey.isEmpty;
    if (byPassword && ApiGate.isRefused(url, _buildHeaders(api))) {
      setState(() { _connected = false; _statusKey = 'err_unauthorized'; });
      return;
    }
    _client = http.Client();
    try {
      final request = http.Request('GET', url)..followRedirects = false;
      request.headers.addAll(api.storage.url.isNotEmpty ? _buildHeaders(api) : {});

      final response = await _client!.send(request);

      if (!mounted) return;
      if (response.statusCode != 200) {
        final refused = response.statusCode == 401 || (response.headers['location'] ?? '').contains('/login');
        if (byPassword && refused) ApiGate.refuse(url, request.headers);
        setState(() { _connected = false; _statusKey = refused ? 'err_unauthorized' : 'snack_error'; });
        return;
      }
      setState(() { _connected = true; _statusKey = 'status_waiting'; });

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
          if (mounted) setState(() { _connected = false; _statusKey = 'err_offline'; });
        },
      );
    } catch (e) {
      if (mounted) setState(() { _connected = false; _statusKey = 'err_offline'; });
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
      _lines.add(visible(line));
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
      return AppTheme.red;
    }
    if (lower.contains('warn')) return AppTheme.yellow;
    if (lower.contains('info')) return AppTheme.blue;
    return AppTheme.text2;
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
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bg,
        elevation: 0,
        title: Row(
          children: [
            Icon(Icons.podcasts_rounded, color: _connected ? AppTheme.green : AppTheme.red, size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                widget.filename,
                style: TextStyle(fontSize: 12, color: AppTheme.text2, fontFamily: 'monospace'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.delete_outline, size: 18, color: AppTheme.muted),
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
                    style: TextStyle(fontSize: 14, color: AppTheme.text, fontFamily: 'monospace'),
                    decoration: InputDecoration(
                      hintText: context.tr('hint_filter'),
                      hintStyle: TextStyle(color: AppTheme.muted, fontSize: 14),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Checkbox(
                      value: _autoScroll,
                      onChanged: (v) => setState(() => _autoScroll = v ?? true),
                      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppTheme.accent : null),
                      side: BorderSide(color: AppTheme.muted),
                    ),
                    Text(context.tr('lbl_auto_scroll'), style: TextStyle(color: AppTheme.muted, fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(padding: const EdgeInsets.all(side), child: Text(context.tr(_statusKey), textAlign: TextAlign.center, style: TextStyle(color: AppTheme.muted, fontSize: 14))),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: pagePadding(context, 8),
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
                Icon(Icons.circle, size: 8, color: _connected ? AppTheme.green : AppTheme.red),
                const SizedBox(width: 6),
                Expanded(child: Text(context.tr(_statusKey), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppTheme.muted, fontSize: 11))),
                Text('${filtered.length} ${context.tr('lbl_lines')}', style: TextStyle(color: AppTheme.muted, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
