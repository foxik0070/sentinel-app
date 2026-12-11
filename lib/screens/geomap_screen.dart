import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class GeomapScreen extends StatefulWidget {
  const GeomapScreen({super.key});
  @override
  State<GeomapScreen> createState() => _GeomapScreenState();
}

class _GeomapScreenState extends State<GeomapScreen> {
  List _agents = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final d = await api.fetchGeomap();
    if (mounted) setState(() { _agents = d; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Group by country
    final Map<String, List<Map>> byCountry = {};
    for (final a in _agents) {
      final m = a as Map;
      final country = (m['country'] as String?)?.isNotEmpty == true ? m['country'] as String : context.tr('lbl_private_network');
      byCountry.putIfAbsent(country, () => []).add(m);
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.public_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_geomap'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          if (!_loading) ...[
            const SizedBox(width: 8),
            Text('(${_agents.length})', style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _agents.isEmpty
              ? Center(child: Text(context.tr('empty_geomap'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(12), children: byCountry.entries.map((entry) {
                    final country = entry.key;
                    final agents  = entry.value;
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6, top: 10),
                        child: Row(children: [
                          const Icon(Icons.flag_rounded, size: 13, color: Colors.grey),
                          const SizedBox(width: 6),
                          Text(country.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1, color: Colors.grey)),
                          const SizedBox(width: 6),
                          Text('(${agents.length})', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                        ]),
                      ),
                      ...agents.map((a) {
                        final hostname = a['hostname'] as String? ?? '?';
                        final status   = a['status']   as String? ?? '';
                        final city     = a['city']     as String? ?? '';
                        final lat      = a['lat'];
                        final lon      = a['lon'];
                        final ip       = a['ip']       as String? ?? '';
                        final isOnline = status.toUpperCase() == 'ONLINE';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border(left: BorderSide(color: isOnline ? Colors.green : Colors.red, width: 3)),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5)],
                          ),
                          child: Row(children: [
                            Container(
                              width: 36, height: 36,
                              decoration: BoxDecoration(color: (isOnline ? Colors.green : Colors.red).withValues(alpha: 0.12), shape: BoxShape.circle),
                              child: Icon(Icons.computer_rounded, size: 18, color: isOnline ? Colors.green : Colors.red),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(hostname, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                              Row(children: [
                                if (city.isNotEmpty) ...[
                                  const Icon(Icons.location_on_rounded, size: 10, color: Colors.grey),
                                  const SizedBox(width: 2),
                                  Text(city, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                                  const SizedBox(width: 8),
                                ],
                                if (ip.isNotEmpty) Text(ip, style: const TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'monospace')),
                              ]),
                            ])),
                            if (lat != null && lon != null)
                              Text('${(lat as num).toStringAsFixed(2)}, ${(lon as num).toStringAsFixed(2)}', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                          ]),
                        );
                      }),
                    ]);
                  }).toList()),
                ),
    );
  }
}
