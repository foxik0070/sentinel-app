import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import '../services/storage_service.dart';
import '../services/biometric_service.dart';
import '../services/api_ext_security.dart';
import '../services/api_ext_overview.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final BiometricService _biometricService = BiometricService();
  final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();

  // 2FA state
  bool? _twoFaEnabled;
  bool _twoFaLoading = false;

  @override
  void initState() {
    super.initState();
    _initLocalNotifications();
    _load2faStatus();
  }

  Future<void> _load2faStatus() async {
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetch2faStatus();
    if (mounted) setState(() => _twoFaEnabled = data['enabled'] as bool? ?? false);
  }

  Future<void> _show2faSetupDialog() async {
    setState(() => _twoFaLoading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.setup2fa();
    if (!mounted) return;
    setState(() => _twoFaLoading = false);
    if (data.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_error')), backgroundColor: Colors.red));
      return;
    }
    final secret = data['secret'] as String? ?? '';
    final qrB64 = data['qr_png_b64'] as String? ?? '';
    final codeCtrl = TextEditingController();
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Row(children: [
            Icon(Icons.security_rounded, color: AppTheme.accent, size: 20),
            const SizedBox(width: 8),
            Text(context.tr('twofa_setup_title')),
          ]),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(context.tr('twofa_setup_scan'), style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 12),
              if (qrB64.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(base64Decode(qrB64), width: 180, height: 180, fit: BoxFit.contain),
                ),
              const SizedBox(height: 12),
              Text(context.tr('twofa_secret_label'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: Text(secret, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
                IconButton(
                  icon: Icon(Icons.copy_rounded, size: 16, color: AppTheme.accent),
                  padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: secret));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_copied'))));
                  },
                ),
              ]),
              const SizedBox(height: 16),
              TextField(
                controller: codeCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(
                  labelText: context.tr('twofa_code_label'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  isDense: true,
                  counterText: '',
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
              onPressed: () async {
                final code = codeCtrl.text.trim();
                if (code.length != 6) return;
                Navigator.pop(ctx);
                final ok = await api.enable2fa(code);
                if (!mounted) return;
                if (ok) {
                  setState(() => _twoFaEnabled = true);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('twofa_enabled_ok')), backgroundColor: Colors.green));
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('twofa_invalid_code')), backgroundColor: Colors.red));
                }
              },
              child: Text(context.tr('twofa_btn_activate')),
            ),
          ],
        ),
      ),
    );
    codeCtrl.dispose();
  }

  Future<void> _show2faDisableDialog() async {
    final codeCtrl = TextEditingController();
    final api = context.read<SentinelProvider>().apiService;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Row(children: [
          const Icon(Icons.lock_open_rounded, color: Colors.orange, size: 20),
          const SizedBox(width: 8),
          Text(context.tr('twofa_disable_title')),
        ]),
        content: TextField(
          controller: codeCtrl,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: InputDecoration(
            labelText: context.tr('twofa_code_label'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            isDense: true,
            counterText: '',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () async {
              final code = codeCtrl.text.trim();
              if (code.length != 6) return;
              Navigator.pop(ctx);
              final ok = await api.disable2fa(code);
              if (!mounted) return;
              if (ok) {
                setState(() => _twoFaEnabled = false);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('twofa_disabled_ok')), backgroundColor: Colors.orange));
              } else {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('twofa_invalid_code')), backgroundColor: Colors.red));
              }
            },
            child: Text(context.tr('twofa_btn_disable')),
          ),
        ],
      ),
    );
    codeCtrl.dispose();
  }

  Future<void> _initLocalNotifications() async {
    const settings = InitializationSettings(android: AndroidInitializationSettings('@mipmap/launcher_icon'));
    await _notificationsPlugin.initialize(settings: settings);
  }

  Future<void> _triggerTestNotification() async {
    final androidPlugin = _notificationsPlugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    await _notificationsPlugin.show(
      id: DateTime.now().millisecond,
      title: context.tr('notif_test_title'),
      body: context.tr('snack_test_notif'),
      notificationDetails: const NotificationDetails(android: AndroidNotificationDetails('sentinel_test_channel', 'Sentinel Test Notifications', importance: Importance.max, priority: Priority.high)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storage = Provider.of<StorageService>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locale = storage.locale;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(children: [
          Container(
            width: 30, height: 30,
            decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
            child: Icon(Icons.settings_rounded, color: AppTheme.accent, size: 18),
          ),
          const SizedBox(width: 10),
          Flexible(child: Text(context.tr('title_settings'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Language ─────────────────────────────────────────
          _sectionLabel(context.tr('sett_section_language'), Icons.language_rounded, isDark),
          const SizedBox(height: 8),
          Row(children: [
            _langButton('🇨🇿', context.tr('sett_lang_cs'), 'cs', locale, isDark, () => storage.setLocale('cs')),
            const SizedBox(width: 10),
            _langButton('🇬🇧', context.tr('sett_lang_en'), 'en', locale, isDark, () => storage.setLocale('en')),
          ]),
          const SizedBox(height: 20),

          // ── Appearance ───────────────────────────────────────
          _sectionLabel(context.tr('sett_section_appearance'), Icons.palette_outlined, isDark),
          const SizedBox(height: 8),
          _settingsCard(isDark, [
            _themePicker(context, storage, isDark),
          ]),
          const SizedBox(height: 20),

          // ── Security ─────────────────────────────────────────
          _sectionLabel(context.tr('sett_section_security'), Icons.security_rounded, isDark),
          const SizedBox(height: 8),
          _settingsCard(isDark, [
            _switchTile(context.tr('sett_biometric'), context.tr('sett_biometric_sub'), Icons.fingerprint_rounded, AppTheme.accent, storage.isBiometricEnabled, (val) async {
              if (val) {
                if (await _biometricService.authenticate()) await storage.setBiometricEnabled(true);
              } else {
                await storage.setBiometricEnabled(false);
              }
            }, isDark),
            _divider(isDark),
            _switchTile(context.tr('sett_notifications'), context.tr('sett_notifications_sub'), Icons.notifications_rounded, Colors.orange, storage.notificationsEnabled, (v) => storage.setNotificationsEnabled(v), isDark),
            _divider(isDark),
            _switchTile(context.tr('sett_bg_mode'), context.tr('sett_bg_mode_sub'), Icons.sync_rounded, Colors.green, storage.isBackgroundModeEnabled, (val) async {
              await storage.setBackgroundModeEnabled(val);
              final service = FlutterBackgroundService();
              if (val) {
                await service.startService();
              } else {
                service.invoke('stopService');
              }
            }, isDark),
            _divider(isDark),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: Icon(Icons.notification_important_rounded, size: 16, color: AppTheme.accent),
                  label: Text(context.tr('btn_test_notif'), style: TextStyle(color: AppTheme.accent, fontSize: 13)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppTheme.accent),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onPressed: () async {
                    await _triggerTestNotification();
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: const Color(0xff107c10), content: Text(context.tr('snack_test_notif'))));
                  },
                ),
              ),
            ),
          ]),
          const SizedBox(height: 20),

          // ── Polling interval ─────────────────────────────────
          _sectionLabel(context.tr('sett_section_polling'), Icons.update_rounded, isDark),
          const SizedBox(height: 8),
          _settingsCard(isDark, [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.timer_rounded, size: 18, color: Colors.teal),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('sett_poll_interval'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.text)),
                    Text(context.tr('sett_poll_interval_sub'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  ])),
                  Text('${storage.pollingInterval}s', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
                ]),
                const SizedBox(height: 8),
                Row(children: [10, 15, 30, 60, 120].map((s) {
                  final sel = storage.pollingInterval == s;
                  return Expanded(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: GestureDetector(
                      onTap: () => storage.setPollingInterval(s),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: sel ? Colors.teal.withValues(alpha: 0.15) : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: sel ? Colors.teal : Colors.grey.withValues(alpha: 0.3)),
                        ),
                        child: Text('${s}s', style: TextStyle(fontSize: 10, fontWeight: sel ? FontWeight.bold : FontWeight.normal, color: sel ? Colors.teal : Colors.grey), textAlign: TextAlign.center),
                      ),
                    ),
                  ));
                }).toList()),
              ]),
            ),
          ]),
          const SizedBox(height: 20),

          // ── API Key ───────────────────────────────────────────
          _sectionLabel(context.tr('login_api_key'), Icons.key_rounded, isDark),
          const SizedBox(height: 8),
          _settingsCard(isDark, [
            Padding(
              padding: const EdgeInsets.all(14),
              child: _ApiKeyEditor(isDark: isDark),
            ),
          ]),
          const SizedBox(height: 20),

          // ── Connection ───────────────────────────────────────
          _sectionLabel(context.tr('sett_section_dev'), Icons.info_outline_rounded, isDark),
          const SizedBox(height: 8),
          _settingsCard(isDark, [
            _infoTile(context.tr('lbl_author'), 'FoxiK', Icons.person_outline_rounded, isDark),
            _divider(isDark),
            _infoTile(context.tr('lbl_email'), 'foxik0070@gmail.com', Icons.email_outlined, isDark),
            _divider(isDark),
            _infoTile(context.tr('lbl_version'), 'v${storage.appVersion}', Icons.verified_rounded, isDark),
          ]),
          const SizedBox(height: 20),

          // ── Security: 2FA ────────────────────────────────────
          _sectionLabel(context.tr('sett_section_2fa'), Icons.lock_outlined, isDark),
          const SizedBox(height: 8),
          _settingsCard(isDark, [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 34, height: 34,
                    decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                    child: Icon(Icons.security_rounded, size: 18, color: AppTheme.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('twofa_label'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.text)),
                    Text(context.tr('twofa_sub'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  ])),
                  if (_twoFaEnabled == true)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                      child: Text(context.tr('twofa_badge_active'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green)),
                    ),
                  if (_twoFaEnabled == false)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                      child: Text(context.tr('twofa_badge_inactive'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red)),
                    ),
                  if (_twoFaEnabled == null)
                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent)),
                ]),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: _twoFaLoading
                      ? Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent)))
                      : _twoFaEnabled == true
                          ? OutlinedButton.icon(
                              icon: const Icon(Icons.lock_open_rounded, size: 16, color: Colors.orange),
                              label: Text(context.tr('twofa_btn_disable'), style: const TextStyle(color: Colors.orange, fontSize: 13)),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: Colors.orange.withValues(alpha: 0.5)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                              onPressed: _show2faDisableDialog,
                            )
                          : ElevatedButton.icon(
                              icon: const Icon(Icons.security_rounded, size: 16),
                              label: Text(context.tr('twofa_btn_enable'), style: const TextStyle(fontSize: 13)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.accent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                              onPressed: _twoFaEnabled == null ? null : _show2faSetupDialog,
                            ),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 20),

          // ── Logout ───────────────────────────────────────────
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.red),
              label: Text(context.tr('btn_logout'), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.red.withValues(alpha: 0.4)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () => storage.clearSettings(),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  /// The look of the app: the same presets as Sentinel and Sentinel Alert.
  Widget _themePicker(BuildContext context, StorageService storage, bool isDark) {
    final current = AppTheme.normalize(storage.themePreset);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('sett_theme'), style: TextStyle(color: AppTheme.text, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(context.tr('sett_theme_sub'), style: TextStyle(color: AppTheme.muted, fontSize: 12)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in AppTheme.order)
                ChoiceChip(
                  label: Text(context.tr('theme_$name')),
                  selected: current == name,
                  onSelected: (_) {
                    storage.setThemePreset(name);
                    // The account keeps the same choice for the web interface; a failure here does not matter.
                    Provider.of<SentinelProvider>(context, listen: false).apiService.saveUserTheme(name);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label, IconData icon, bool isDark) {
    return Row(children: [
      Icon(icon, size: 14, color: AppTheme.faint),
      const SizedBox(width: 6),
      Text(label.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1, color: AppTheme.faint)),
    ]);
  }

  Widget _settingsCard(bool isDark, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(children: children),
    );
  }

  Widget _switchTile(String title, String subtitle, IconData icon, Color iconColor, bool value, ValueChanged<bool> onChanged, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(children: [
        Container(width: 34, height: 34, decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)), child: Icon(icon, size: 18, color: iconColor)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.text)),
          Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ])),
        Switch(value: value, onChanged: onChanged, activeThumbColor: AppTheme.accent, activeTrackColor: AppTheme.accent.withValues(alpha: 0.3)),
      ]),
    );
  }

  Widget _infoTile(String label, String value, IconData icon, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        Icon(icon, size: 18, color: Colors.grey),
        const SizedBox(width: 12),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
        const Spacer(),
        Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text)),
      ]),
    );
  }

  Widget _langButton(String flag, String name, String code, String locale, bool isDark, VoidCallback onTap) {
    final selected = locale == code;
    return Expanded(child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppTheme.accent.withValues(alpha: 0.12) : (AppTheme.card),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? AppTheme.accent : (AppTheme.line), width: selected ? 2 : 1),
          boxShadow: selected ? [BoxShadow(color: AppTheme.accent.withValues(alpha: 0.2), blurRadius: 8)] : [],
        ),
        child: Column(children: [
          Text(flag, style: const TextStyle(fontSize: 28)),
          const SizedBox(height: 6),
          Text(name, style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.bold : FontWeight.normal, color: selected ? AppTheme.accent : Colors.grey)),
        ]),
      ),
    ));
  }

  Widget _divider(bool isDark) => Divider(height: 1, color: AppTheme.line, indent: 14, endIndent: 14);
}

class _ApiKeyEditor extends StatefulWidget {
  final bool isDark;
  const _ApiKeyEditor({required this.isDark});
  @override
  State<_ApiKeyEditor> createState() => _ApiKeyEditorState();
}

class _ApiKeyEditorState extends State<_ApiKeyEditor> {
  late TextEditingController _ctrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: Provider.of<StorageService>(context, listen: false).apiKey,
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await Provider.of<StorageService>(context, listen: false).setApiKey(_ctrl.text.trim());
    if (mounted) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.tr('snack_saved')),
        backgroundColor: const Color(0xff107c10),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(context.tr('login_api_key_hint'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            style: TextStyle(fontSize: 12, color: AppTheme.text),
            decoration: InputDecoration(
              hintText: context.tr('hint_hex_key'),
              hintStyle: const TextStyle(fontSize: 11, color: Colors.grey),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.3))),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _saving
            ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent))
            : GestureDetector(
                onTap: _save,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: AppTheme.accent, borderRadius: BorderRadius.circular(8)),
                  child: Text(context.tr('btn_save'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ),
      ]),
    ]);
  }
}
