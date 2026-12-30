import 'package:flutter/material.dart';

import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_http.dart';
import '../theme/app_theme.dart';
import 'mode_strip.dart';

/// Under every screen of one Sentinel: it does not answer, or the last reading failed, so an empty list means nothing.
class ReadFailureBanner extends StatelessWidget {
  final SentinelProvider session;
  final Widget child;
  const ReadFailureBanner({required this.session, required this.child, super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([session, ApiReads.last]),
        builder: (context, _) {
          final reason = ApiReads.last.value, off = !session.isLive && session.mode != Mode.connecting;
          return Column(children: [
            // The same place in the tree with and without the strip: the screen keeps its state.
            Expanded(child: MediaQuery.removePadding(context: context, removeBottom: off || reason != null, child: child)),
            if (off)
              Material(color: AppTheme.bg, child: SafeArea(top: false, child: ModeLine([session])))
            else if (reason != null)
              Material(
                color: AppTheme.orange,
                child: SafeArea(
                  top: false,
                  child: Row(children: [
                    const SizedBox(width: 12),
                    Expanded(child: Text(failedText(context, reason), style: TextStyle(color: AppTheme.onFill, fontSize: 13))),
                    IconButton(icon: Icon(Icons.close, color: AppTheme.onFill, size: 18), onPressed: () => ApiReads.last.value = null),
                  ]),
                ),
              ),
          ]);
        },
      );
}

/// A failure belongs to the screen it happened on.
class ReadFailureReset extends NavigatorObserver {
  @override
  void didPush(Route route, Route? previousRoute) => ApiReads.last.value = null;
  @override
  void didPop(Route route, Route? previousRoute) => ApiReads.last.value = null;
}
