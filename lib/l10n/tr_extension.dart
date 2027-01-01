import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/storage_service.dart';
import 'strings.dart';

extension AppTr on BuildContext {
  String trn(String key, int n) => S.count(Provider.of<StorageService>(this, listen: false).locale, key, n);

  String tr(String key, {List<String>? args}) {
    final locale = Provider.of<StorageService>(this, listen: false).locale;
    String s = S.tr(locale, key);
    if (args != null) {
      for (int i = 0; i < args.length; i++) {
        s = s.replaceAll('{$i}', args[i]);
      }
    }
    return s;
  }
}
