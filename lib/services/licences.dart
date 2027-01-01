import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The libraries for Android inside the app; Flutter lists only the packages written in Dart.
void addLicences() => LicenseRegistry.addLicense(() async* {
      final apache = await rootBundle.loadString('assets/licences/apache-2.0.txt');
      yield LicenseEntryWithLineBreaks(const ['ZXing', 'ZXing Android Embedded', 'Tink', 'Gson', 'AndroidX', 'Kotlin'], apache);
      yield const LicenseEntryWithLineBreaks(['libsodium'], _isc);
      yield const LicenseEntryWithLineBreaks(['desugar_jdk_libs'], _openJdk);
    });

const _isc = '''
ISC License

Copyright (c) 2013-2024
Frank Denis <j at pureftpd dot org>

Permission to use, copy, modify, and/or distribute this software for any purpose with or without fee is hereby granted, provided that the above copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
''';

const _openJdk = '''
Parts of the Java library from OpenJDK, under the GNU General Public License, version 2, with the Classpath Exception.

https://openjdk.org/legal/gplv2+ce.html
https://github.com/google/desugar_jdk_libs
''';
