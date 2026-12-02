import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class HwDevicesScreen extends StatefulWidget {
  const HwDevicesScreen({super.key});

  @override
  State<HwDevicesScreen> createState() => _HwDevicesScreenState();
}

class _HwDevicesScreenState extends State<HwDevicesScreen> {
  List<dynamic> _devices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchHwDevices();
    if (mounted) setState(() { _devices = data; _loading = false; });
  }

  void _registerDialog() {
    final hostnameC = TextEditingController();
    final urlC = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(children: [
          const Icon(Icons.developer_board_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Text(context.tr('dlg_register_hw')),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: hostnameC, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: 'hostname (sentinel-hw-...)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
          const SizedBox(height: 12),
          TextField(controller: urlC, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_web_ui_url'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            onPressed: () async {
              Navigator.pop(ctx);
              final api = context.read<SentinelProvider>().apiService;
              final result = await api.registerHwDevice(hostnameC.text.trim(), webUiUrl: urlC.text.trim());
              if (!mounted) return;
              final ok = result['status'] == 'ok';
              final token = result['token'] ?? '';
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
                duration: const Duration(seconds: 15),
                content: Text(ok ? '${context.tr('snack_registered')} $token' : '${context.tr('snack_error')}: ${result['message'] ?? ''}'),
              ));
              if (ok) _load();
            },
            child: Text(context.tr('btn_register')),
          ),
        ],
      ),
    );
  }

  Future<void> _showLive(String hostname) async {
    final api = context.read<SentinelProvider>().apiService;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        backgroundColor: Color(0xff1a1a1a),
        content: SizedBox(height: 60, child: Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))),
      ),
    );
    final data = await api.fetchHwLive(hostname);
    if (!mounted) return;
    Navigator.pop(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xff1a1a1a),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(children: [
          const Icon(Icons.developer_board_rounded, color: Color(0xff0078d4), size: 18),
          const SizedBox(width: 8),
          Text('Live: $hostname', style: const TextStyle(color: Colors.white, fontSize: 14)),
        ]),
        content: data.isEmpty
            ? Text(context.tr('err_hw_live_failed'), style: const TextStyle(color: Colors.white54))
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: data.entries.map((e) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 110, child: Text('${e.key}:', style: const TextStyle(color: Colors.grey, fontSize: 11))),
                      Expanded(child: Text('${e.value}', style: const TextStyle(color: Colors.white70, fontSize: 11))),
                    ]),
                  )).toList(),
                ),
              ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_close')))],
      ),
    );
  }

  Future<void> _delete(String hostname) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(context.tr('dlg_delete_hw')),
        content: Text(hostname),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('btn_delete'))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteHwDevice(hostname);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_deleted') : context.tr('snack_error'))));
      if (ok) _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.developer_board_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_hw_devices'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_hw_devices_screen',
        backgroundColor: const Color(0xff0078d4),
        onPressed: _registerDialog,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _devices.isEmpty
              ? Center(child: Text(context.tr('empty_no_hw_devices'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _devices.length,
                    itemBuilder: (_, i) {
                      final d = _devices[i] as Map<String, dynamic>;
                      final online = d['online'] == true;
                      final hostname = d['hostname'] ?? '?';
                      final issues = d['active_issues'] ?? 0;
                      final lastSeen = d['last_seen'] ?? '?';
                      final webUrl = d['web_ui_url'] ?? '';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          border: Border.all(color: online ? Colors.green.withValues(alpha: 0.4) : Colors.red.withValues(alpha: 0.3), width: 1.5),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(children: [
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(children: [
                              Container(
                                width: 40, height: 40,
                                decoration: BoxDecoration(
                                  color: (online ? Colors.green : Colors.red).withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.developer_board_rounded, size: 20, color: online ? Colors.green : Colors.red),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(hostname, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                                const SizedBox(height: 3),
                                Text(context.tr('lbl_last_seen') + ' ' + lastSeen, style: const TextStyle(color: Colors.grey, fontSize: 11)),
                              ])),
                              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: (online ? Colors.green : Colors.red).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                                  child: Text(online ? 'ONLINE' : 'OFFLINE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: online ? Colors.green : Colors.red)),
                                ),
                                const SizedBox(height: 4),
                                Text('$issues ${context.tr('lbl_active_inc')}', style: TextStyle(fontSize: 10, color: issues > 0 ? Colors.red : Colors.grey)),
                              ]),
                            ]),
                          ),
                          if (webUrl.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
                              child: Row(children: [
                                const Icon(Icons.link_rounded, size: 12, color: Colors.grey),
                                const SizedBox(width: 4),
                                Expanded(child: Text(webUrl, style: const TextStyle(fontSize: 10, color: Colors.grey), overflow: TextOverflow.ellipsis)),
                                IconButton(icon: const Icon(Icons.copy, size: 14, color: Colors.grey), padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: () => Clipboard.setData(ClipboardData(text: webUrl))),
                              ]),
                            ),
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(children: [
                              TextButton.icon(icon: const Icon(Icons.monitor_heart_outlined, size: 14), label: Text(context.tr('btn_live'), style: const TextStyle(fontSize: 11)), onPressed: () => _showLive(hostname)),
                              const Spacer(),
                              IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red), onPressed: () => _delete(hostname)),
                            ]),
                          ),
                        ]),
                      );
                    },
                  ),
                ),
    );
  }
}
