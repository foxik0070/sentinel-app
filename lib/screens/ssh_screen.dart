import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class SshScreen extends StatefulWidget {
  const SshScreen({super.key});

  @override
  State<SshScreen> createState() => _SshScreenState();
}

class _SshScreenState extends State<SshScreen> {
  final _hostCtrl = TextEditingController();
  final _cmdCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  List<Map<String, dynamic>> _allowedCmds = [];
  final List<_SshEntry> _history = [];
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _loadAllowed();
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _cmdCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAllowed() async {
    final api = context.read<SentinelProvider>().apiService;
    final raw = await api.fetchAllowedCommands();
    if (mounted) setState(() => _allowedCmds = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList());
  }

  Future<void> _run() async {
    final host = _hostCtrl.text.trim();
    final cmd = _cmdCtrl.text.trim();
    if (host.isEmpty || cmd.isEmpty) return;
    setState(() { _running = true; });
    final api = context.read<SentinelProvider>().apiService;
    final result = await api.executeSshCommand(host, cmd);
    if (mounted) {
      final output = result['output'] ?? result['message'] ?? result.toString();
      final success = result['success'] == true || result['status'] == 'ok';
      setState(() {
        _history.add(_SshEntry(host: host, cmd: cmd, output: output, success: success, ts: DateTime.now()));
        _running = false;
      });
      _cmdCtrl.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xff0d0d0d),
        elevation: 0,
        title: Row(children: [
          Container(width: 28, height: 28, decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)), child: const Icon(Icons.terminal_rounded, color: Colors.green, size: 16)),
          const SizedBox(width: 10),
          Flexible(child: Text(context.tr('title_ssh'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'monospace'))),
          const SizedBox(width: 8),
          if (_running) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.green)),
        ]),
        actions: [
          if (_history.isNotEmpty)
            IconButton(icon: const Icon(Icons.clear_all_rounded, size: 18, color: Colors.grey), onPressed: () => setState(() => _history.clear())),
        ],
      ),
      body: Column(children: [
        // Quick commands chips
        if (_allowedCmds.isNotEmpty)
          Container(
            height: 36,
            color: const Color(0xff111111),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              itemCount: _allowedCmds.length,
              itemBuilder: (_, i) {
                final r = _allowedCmds[i];
                return GestureDetector(
                  onTap: () => setState(() => _cmdCtrl.text = r['pattern'] ?? ''),
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.1), border: Border.all(color: Colors.green.withValues(alpha: 0.3)), borderRadius: BorderRadius.circular(4)),
                    child: Text(r['pattern'] ?? '', style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Colors.green)),
                  ),
                );
              },
            ),
          ),

        // Terminal output
        Expanded(
          child: _history.isEmpty
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.terminal_rounded, size: 40, color: Colors.white12),
                  const SizedBox(height: 12),
                  Text(context.tr('lbl_output_here'), style: const TextStyle(color: Colors.white24, fontSize: 13, fontFamily: 'monospace')),
                ]))
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(12),
                  itemCount: _history.length,
                  itemBuilder: (_, i) {
                    final e = _history[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        // Command line
                        Row(children: [
                          Text('${e.ts.hour.toString().padLeft(2,'0')}:${e.ts.minute.toString().padLeft(2,'0')}', style: const TextStyle(color: Colors.white24, fontSize: 10, fontFamily: 'monospace')),
                          const SizedBox(width: 8),
                          Text('${e.host} \$', style: const TextStyle(color: Colors.cyan, fontSize: 12, fontFamily: 'monospace')),
                          const SizedBox(width: 6),
                          Expanded(child: Text(e.cmd, style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'))),
                          GestureDetector(
                            onTap: () { Clipboard.setData(ClipboardData(text: e.output)); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_copied')), duration: const Duration(seconds: 1))); },
                            child: const Icon(Icons.copy, size: 14, color: Colors.white24),
                          ),
                        ]),
                        const SizedBox(height: 4),
                        // Output
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xff0a0a0a),
                            borderRadius: BorderRadius.circular(6),
                            border: Border(left: BorderSide(color: e.success ? Colors.green : Colors.red, width: 3)),
                          ),
                          child: Text(e.output, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: e.success ? Colors.greenAccent : Colors.redAccent, height: 1.5)),
                        ),
                      ]),
                    );
                  },
                ),
        ),

        // Input bar
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          color: const Color(0xff0d0d0d),
          child: Row(children: [
            Text('\$', style: const TextStyle(color: Colors.green, fontSize: 16, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _hostCtrl,
                style: const TextStyle(fontSize: 12, color: Colors.cyan, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: context.tr('hint_hostname_ip'),
                  hintStyle: const TextStyle(color: Colors.white24, fontSize: 11),
                  filled: true, fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 3,
              child: TextField(
                controller: _cmdCtrl,
                onSubmitted: (_) => _run(),
                style: const TextStyle(fontSize: 12, color: Colors.white, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: context.tr('hint_ssh_command'),
                  hintStyle: const TextStyle(color: Colors.white24, fontSize: 11),
                  filled: true, fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _running ? null : _run,
              child: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: _running ? Colors.grey.withValues(alpha: 0.2) : Colors.green.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _running ? Colors.grey.withValues(alpha: 0.3) : Colors.green.withValues(alpha: 0.5)),
                ),
                child: _running
                    ? const Center(child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.green)))
                    : const Icon(Icons.play_arrow_rounded, color: Colors.green, size: 20),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _SshEntry {
  final String host, cmd, output;
  final bool success;
  final DateTime ts;
  const _SshEntry({required this.host, required this.cmd, required this.output, required this.success, required this.ts});
}
