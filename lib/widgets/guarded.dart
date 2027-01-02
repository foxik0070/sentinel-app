import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A question the person answers: while it is on the screen no other app may draw over it, and a touch through one that
/// does is not taken (Android; see "guard" of MainActivity).
class Guarded extends StatefulWidget {
  final Widget child;
  const Guarded({super.key, required this.child});

  @override
  State<Guarded> createState() => _GuardedState();
}

class _GuardedState extends State<Guarded> {
  static int _open = 0;

  static void _tell(bool on) => const MethodChannel('sentinel/system').invokeMethod<void>('guard', on).catchError((Object _) {});

  @override
  void initState() {
    super.initState();
    if (_open++ == 0) _tell(true);
  }

  @override
  void dispose() {
    if (--_open == 0) _tell(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
