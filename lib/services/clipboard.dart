import 'package:flutter/services.dart';

const _system = MethodChannel('sentinel/system');

/// Copies a text of a Sentinel: Android 13 and newer then does not show it in the preview of the clipboard.
Future<void> copyPrivate(String text) async {
  try {
    await _system.invokeMethod<void>('copyPrivate', text);
  } on MissingPluginException {
    await Clipboard.setData(ClipboardData(text: text));
  } on PlatformException {
    await Clipboard.setData(ClipboardData(text: text));
  }
}

/// The chooser of Android; without it the text goes to the clipboard.
Future<void> shareText(String text) async {
  try {
    await _system.invokeMethod<void>('share', text);
  } on MissingPluginException {
    await copyPrivate(text);
  } on PlatformException {
    await copyPrivate(text);
  }
}
