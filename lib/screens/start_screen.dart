import 'package:flutter/material.dart';

/// Shown while the stored settings are read: the name and the version of the app. It runs before the chosen look is
/// known, so it follows the system and continues the colour of Android's own start screen.
class StartScreen extends StatelessWidget {
  final String version;
  const StartScreen(this.version, {super.key});

  @override
  Widget build(BuildContext context) {
    final dark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    final text = dark ? const Color(0xFFF3F2F1) : const Color(0xFF201F1E);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: dark ? const Color(0xFF0F0F0F) : const Color(0xFFF3F2F1),
        // The picture stands where Android has drawn it: in the middle of the screen; the words are below it.
        child: Column(children: [
          const Spacer(),
          Image.asset('assets/drawn/app.webp', width: 160, height: 160, errorBuilder: (context, error, stack) => const SizedBox(height: 160)),
          Expanded(
            child: Column(children: [
              const SizedBox(height: 16),
              Text('Sentinel', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: text, decoration: TextDecoration.none)),
              const SizedBox(height: 6),
              Text(version, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: text.withValues(alpha: 0.7), decoration: TextDecoration.none)),
            ]),
          ),
        ]),
      ),
    );
  }
}
