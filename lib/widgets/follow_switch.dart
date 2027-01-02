import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../services/follow.dart';
import '../services/instance.dart';
import 'settings_tiles.dart';

/// "Follow" of one finding or machine, see [Follow].
class FollowSwitch extends StatefulWidget {
  final Instance instance;
  final String kind, id;
  const FollowSwitch(this.instance, this.kind, this.id, {super.key});
  @override
  State<FollowSwitch> createState() => _FollowSwitchState();
}

class _FollowSwitchState extends State<FollowSwitch> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _on = Follow.followed(p, widget.instance, widget.kind, widget.id));
    });
  }

  Future<void> _set(bool on) async {
    setState(() => _on = on);
    await Follow.set(await SharedPreferences.getInstance(), widget.instance, widget.kind, widget.id, on);
  }

  @override
  Widget build(BuildContext context) {
    final can = widget.instance.apiKey.isNotEmpty;
    return SettingsSwitch(Icons.visibility_outlined, context.tr('fw_switch'),
        context.tr(!can ? 'fw_needs_key' : widget.instance.isBackgroundModeEnabled || widget.instance.pairing != null ? 'fw_sub' : 'fw_needs_background'),
        _on, _set);
  }
}
