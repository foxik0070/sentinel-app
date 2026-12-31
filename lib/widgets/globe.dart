import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../l10n/tr_extension.dart';
import '../services/alert_api.dart';
import '../theme/app_theme.dart';

/// The page of Alert: only its own origin, no way from the page to the app but the addresses of [GlobeLink.mayOpen].
class WebGlobe implements GlobePage {
  final GlobeLink _link;
  late final WebViewController _web;

  WebGlobe(this._link) {
    _web = WebViewController(onPermissionRequest: (r) => r.deny())
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppTheme.sky)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) => _link.mayOpen(r.url) ? NavigationDecision.navigate : NavigationDecision.prevent,
        onHttpError: (e) => _link.answered(e.request?.uri, e.response?.statusCode ?? 0),
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? false) _link.failed('unreachable');
        },
        onPageFinished: (_) => _link.arrived(),
        onSslAuthError: (e) {
          e.cancel(); // and no way around it
          _link.failed('bad_cert');
        },
      ));
    if (_web.platform case final AndroidWebViewController a) {
      a
        ..setAllowFileAccess(false)
        ..setAllowContentAccess(false)
        ..setGeolocationEnabled(false);
    }
  }

  @override
  void load(Uri address) => _web.loadRequest(address);

  @override
  Widget view() => WebViewWidget(controller: _web);

  // The native page is freed with the controller; until then it does nothing.
  @override
  void dispose() => _web.loadRequest(Uri.parse('about:blank'));
}

/// The globe, or a sentence why it is not there. Not [visible] it is taken out of the window, so the page stops drawing.
class Globe extends StatelessWidget {
  final GlobeLink link;
  final bool visible, full;
  final VoidCallback onFull;
  const Globe(this.link, {required this.visible, required this.full, required this.onFull, super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: link,
        builder: (context, _) {
          final code = link.error, page = link.page;
          return Stack(fit: StackFit.expand, children: [
            if (code != null)
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.public_off_rounded, size: 40, color: AppTheme.dark.muted),
                    const SizedBox(height: 12),
                    Text(context.tr(code == 'unreachable' ? 'al_globe_unreachable' : 'al_err_$code'),
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.4, color: AppTheme.dark.text)),
                    if (code != 'off' && code != 'not_allowed')
                      TextButton(
                          onPressed: link.again,
                          style: TextButton.styleFrom(foregroundColor: AppTheme.dark.accent),
                          child: Text(context.tr('al_again'))),
                  ]),
                ),
              )
            else if (page == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              if (visible) page.view(),
              if (!link.ready) const Center(child: CircularProgressIndicator()),
            ],
            if (code == null || full)
              Positioned(
                left: 8, // on the right the page has its own buttons
                bottom: 8 + (full ? MediaQuery.paddingOf(context).bottom : 0),
                child: IconButton.filledTonal(
                  tooltip: context.tr(full ? 'al_small' : 'al_full'),
                  icon: Icon(full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
                  onPressed: onFull,
                ),
              ),
          ]);
        },
      );
}
