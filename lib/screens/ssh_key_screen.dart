import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class SshKeyScreen extends StatefulWidget {
  const SshKeyScreen({super.key});
  @override
  State<SshKeyScreen> createState() => _SshKeyScreenState();
}

class _SshKeyScreenState extends State<SshKeyScreen> {
  Map<String, dynamic> _config = {};
  bool _loading = true;
  bool _testing = false;
  bool _uploading = false;
  String _testResult = '';
  bool _testOk = false;

  final _testHostCtrl = TextEditingController();
  final _pemCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _testHostCtrl.dispose();
    _pemCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchSshConfig();
    if (mounted) setState(() { _config = data; _loading = false; });
  }

  Future<void> _testConnection() async {
    final host = _testHostCtrl.text.trim();
    if (host.isEmpty) return;
    setState(() { _testing = true; _testResult = ''; });
    final api = context.read<SentinelProvider>().apiService;
    final res = await api.testSshConnection(host);
    if (mounted) setState(() {
      _testing = false;
      _testOk = res['ok'] == true;
      _testResult = res['output'] as String? ?? '';
    });
  }

  Future<void> _uploadKey() async {
    final pem = _pemCtrl.text.trim();
    if (pem.isEmpty) return;
    setState(() => _uploading = true);
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.uploadSshKey(pem);
    if (!mounted) return;
    setState(() => _uploading = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? context.tr('ssh_key_uploaded') : context.tr('snack_error')),
      backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
    ));
    if (ok) { _pemCtrl.clear(); _load(); }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final keyExists = _config['key_exists'] == true;
    final fingerprint = _config['fingerprint'] as String? ?? '';
    final pubkey = _config['pubkey'] as String? ?? '';
    final keyPath = _config['key_path'] as String? ?? '—';
    final sshUser = _config['ssh_user'] as String? ?? '';
    final jumpHost = _config['jump_host'] as String? ?? '';

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.vpn_key_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_ssh_key'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                // Status card
                _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 10, height: 10,
                      decoration: BoxDecoration(
                        color: keyExists ? Colors.green : Colors.orange,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: (keyExists ? Colors.green : Colors.orange).withValues(alpha: 0.5), blurRadius: 6)],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      keyExists ? context.tr('ssh_key_exists') : context.tr('ssh_key_missing'),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: keyExists ? Colors.green : Colors.orange),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  _infoRow(isDark, context.tr('ssh_key_path'), keyPath, mono: true),
                  _infoRow(isDark, context.tr('ssh_user'), sshUser),
                  if (jumpHost.isNotEmpty) _infoRow(isDark, context.tr('ssh_jump_host'), jumpHost),
                  if (fingerprint.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(context.tr('ssh_fingerprint'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    const SizedBox(height: 3),
                    Text(fingerprint, style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Colors.greenAccent)),
                  ],
                ])),
                const SizedBox(height: 12),

                // Public key card
                if (pubkey.isNotEmpty) ...[
                  _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(context.tr('ssh_pubkey'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const Spacer(),
                      TextButton.icon(
                        icon: const Icon(Icons.copy_rounded, size: 14),
                        label: Text(context.tr('btn_copy'), style: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: pubkey));
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_copied')), backgroundColor: const Color(0xff107c10), duration: const Duration(seconds: 1)));
                        },
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(8)),
                      child: Text(pubkey, style: const TextStyle(fontFamily: 'monospace', fontSize: 9, color: Colors.greenAccent), maxLines: 4, overflow: TextOverflow.ellipsis),
                    ),
                  ])),
                  const SizedBox(height: 12),
                ],

                // Test connection
                _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('ssh_test_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextField(
                      controller: _testHostCtrl,
                      style: TextStyle(fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                      decoration: InputDecoration(
                        hintText: context.tr('ssh_host_hint'),
                        hintStyle: const TextStyle(color: Colors.grey, fontSize: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.3))),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    )),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                      onPressed: _testing ? null : _testConnection,
                      child: _testing
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(context.tr('btn_test')),
                    ),
                  ]),
                  if (_testResult.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (_testOk ? Colors.green : Colors.red).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: (_testOk ? Colors.green : Colors.red).withValues(alpha: 0.3)),
                      ),
                      child: Row(children: [
                        Icon(_testOk ? Icons.check_circle_rounded : Icons.error_rounded, size: 14, color: _testOk ? Colors.green : Colors.red),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_testResult, style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: _testOk ? Colors.green : Colors.red))),
                      ]),
                    ),
                  ],
                ])),
                const SizedBox(height: 12),

                // Upload new key
                _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('ssh_upload_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(context.tr('ssh_upload_hint'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _pemCtrl,
                    maxLines: 6,
                    style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Colors.greenAccent),
                    decoration: InputDecoration(
                      hintText: '-----BEGIN OPENSSH PRIVATE KEY-----\n...',
                      hintStyle: const TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'monospace'),
                      filled: true,
                      fillColor: Colors.black,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                      onPressed: _uploading ? null : _uploadKey,
                      icon: _uploading
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.upload_rounded, size: 16),
                      label: Text(_uploading ? context.tr('uploading') : context.tr('ssh_btn_upload')),
                    ),
                  ),
                ])),
              ],
            ),
    );
  }

  Widget _card(bool isDark, {required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: isDark ? const Color(0xff1e1e1e) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border(left: const BorderSide(color: Color(0xff0078d4), width: 3)),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
    ),
    child: child,
  );

  Widget _infoRow(bool isDark, String label, String value, {bool mono = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 110, child: Text(label, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54))),
      Expanded(child: Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87, fontFamily: mono ? 'monospace' : null), overflow: TextOverflow.ellipsis)),
    ]),
  );
}
