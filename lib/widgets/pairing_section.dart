import '../theme/app_theme.dart';
import 'dart:async';

import 'package:background/background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../screens/notices_screen.dart' show allowNotifications;
import '../screens/pairing_screen.dart';
import '../services/background_service.dart';
import '../services/instance.dart';
import '../services/notify_protocol.dart';
import 'finding_bits.dart';
import 'read_screen.dart';
import 'settings_tiles.dart';

const _system = MethodChannel('sentinel/system');

/// Notifications that come without a VPN: pairing, state, refused messages, unpairing.
class PairingSection extends StatefulWidget {
  final Instance instance;
  const PairingSection(this.instance, {super.key});
  @override
  State<PairingSection> createState() => _PairingSectionState();
}

class _PairingSectionState extends State<PairingSection> with WidgetsBindingObserver {
  NotifyState? _state;
  bool? _batteryFree;
  StreamSubscription? _changes;
  Instance get _i => widget.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      _changes = Background.on('pairingChanged').listen((_) => _read());
    } catch (e) {
      debugPrint('Background service: $e');
    }
    _read();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _changes?.cancel();
    super.dispose();
  }

  // Back from the settings of Android.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _read();
  }

  Future<void> _read() async {
    await _i.reloadPairing();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    bool? free;
    try {
      free = await _system.invokeMethod<bool>('batteryFree');
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _state = _i.pairing == null ? null : NotifyState.decode(prefs.getString(NotifyState.keyOf(_i.id)), _i.pairing!.device);
      _batteryFree = free;
    });
  }

  Future<void> _pair() async {
    if (!await allowNotifications(context) || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PairingScreen(_i)));
    await _read();
  }

  Future<void> _unpair() async {
    if (!await confirm(context, context.tr('nt_unpair'), context.tr('nt_unpair_body', args: [_i.name]), context.tr('nt_unpair'), on: _i.name) || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final text = context.tr('nt_unpair_untold');
    final told = await unpair(_i);
    await _read();
    if (!told) messenger.showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 8)));
  }

  @override
  Widget build(BuildContext context) {
    final p = _i.pairing, s = _state;
    if (p == null || s == null) {
      return SettingsSection(context.tr('nt_section'), [
        SettingsTile(Icons.qr_code_scanner_rounded, context.tr('nt_pair'), subtitle: context.tr('nt_pair_sub'), onTap: _pair),
      ]);
    }
    return SettingsSection(context.tr('nt_section'), [
      SettingsTile(Icons.notifications_active_outlined, context.tr(s.active ? s.link : s.link == 'bg_listening' ? 'nt_pending' : s.link), subtitle: p.url.host),
      if (s.silentSince > 0)
        SettingsTile(Icons.volume_off_rounded, context.tr('nt_silent'),
            subtitle: context.tr('nt_silent_text', args: [_i.name, localTime(s.silentSince)]), color: AppTheme.orange),
      if (const {'nt_unauthorized', 'nt_gone'}.contains(s.link))
        SettingsTile(Icons.qr_code_scanner_rounded, context.tr('nt_pair_again'), subtitle: context.tr('nt_pair_sub'), onTap: _pair),
      SettingsTile(Icons.fingerprint_rounded, context.tr('nt_fingerprint'), subtitle: '${p.fingerprint}\n${context.tr('nt_fingerprint_sub')}'),
      SettingsTile(Icons.gpp_maybe_outlined, context.tr('nt_refused', args: ['${s.refused}']),
          subtitle: context.tr('nt_refused_sub'), color: s.refused > 0 ? AppTheme.orange : null),
      SettingsTile(Icons.tune_rounded, context.tr('nt_channels'), subtitle: context.tr('nt_channels_sub'), onTap: () => _system.invokeMethod('notifications')),
      if (_batteryFree == false)
        SettingsTile(Icons.battery_alert_rounded, context.tr('nt_battery'), subtitle: context.tr('nt_battery_sub'), color: AppTheme.orange, onTap: () => _system.invokeMethod('battery')),
      SettingsTile(Icons.link_off_rounded, context.tr('nt_unpair'), subtitle: context.tr('nt_unpair_sub'), color: AppTheme.red, onTap: _unpair),
    ]);
  }
}
