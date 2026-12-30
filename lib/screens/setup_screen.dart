import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../services/biometric_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/settings_tiles.dart';
import 'notices_screen.dart';

/// Shows the guide once, after the first Sentinel of the phone was added.
Future<void> offerSetup(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (!(prefs.getBool(StorageService.setupKey) ?? false)) return;
  await prefs.remove(StorageService.setupKey);
  if (context.mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen()));
}

/// The four things a new phone needs: a Sentinel, notifications, the lock and a battery that lets them come.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> with WidgetsBindingObserver {
  static const _system = MethodChannel('sentinel/system');

  /// Null while unknown, or where Android cannot be asked.
  bool? _batteryFree;
  bool _hasLock = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _look();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the settings of the system.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _look();
  }

  Future<void> _look() async {
    bool? free;
    try {
      free = await _system.invokeMethod<bool>('batteryFree');
    } catch (e) {
      debugPrint('Battery: ${e.runtimeType}');
    }
    final lock = await BiometricService.isAvailable();
    if (!mounted) return;
    setState(() {
      _batteryFree = free;
      _hasLock = lock;
    });
  }

  Future<void> _lock() async {
    final storage = context.read<StorageService>();
    if (await BiometricService.ask(storage.locale, context.tr('bio_open')) == Person.confirmed) await storage.setBiometricEnabled(true);
  }

  Widget _step(String title, bool done, String text, VoidCallback? act) => SettingsTile(
        done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
        context.tr(title),
        subtitle: '${context.tr(done ? 'setup_done' : 'setup_todo')} · $text',
        color: done ? null : AppTheme.text,
        trailing: done || act == null ? null : Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
        onTap: done ? null : act,
      );

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>(), all = storage.instances;
    final sentinel = all.where((i) => i.hasSignIn || i.noticesOnly).isNotEmpty;
    final notices = all.any((i) => i.pairing != null || i.notificationsEnabled || i.isBackgroundModeEnabled);
    final current = storage.current;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('setup_title'))),
      body: ListView(padding: pagePadding(context), children: [
        _step('setup_sentinel', sentinel, context.tr(all.isNotEmpty && all.every((i) => i.noticesOnly) ? 'setup_sentinel_notices' : 'setup_sentinel_text'),
            () => Navigator.pop(context)),
        _step('setup_notices', notices, context.tr('setup_notices_text'),
            current == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => NoticesScreen(only: current)))),
        _step('setup_lock', storage.isBiometricEnabled, context.tr(_hasLock ? 'setup_lock_text' : 'setup_lock_none'), _hasLock ? _lock : null),
        _step('setup_battery', _batteryFree == true, context.tr('setup_battery_text'),
            () => _system.invokeMethod('battery').catchError((Object e) => debugPrint('Battery: ${e.runtimeType}'))),
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 16, side, 0),
          child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: () => Navigator.pop(context), child: Text(context.tr('setup_close'))),
        ),
      ]),
    );
  }
}
