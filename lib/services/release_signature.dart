import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Checks a detached OpenPGP signature (`gpg --armor --detach-sign`) of the release key of Sentinel, which signs what the
/// repository says about the updates. Only what that command makes is understood: version 4, RSA, SHA-256 or SHA-512,
/// of a binary document. Anything else is refused. The expiry of the key is not looked at: a new key comes with a new app.
class ReleaseSignature {
  ReleaseSignature._();

  /// The public keys a signature may come from: keys/sentinel-release.asc of the packaging, fingerprint
  /// A221 EB81 4566 FCCE 99B1 9EBF 240E E2E1 1D07 03AC. A new key is added here before the old one stops signing.
  static final List<({BigInt n, BigInt e})> release = [
    (
      n: BigInt.parse(
      'a7199d4d82a9aa2ab6a98fdf8901b90478e3cb41dca7b9640f42a385468d457d81a28956f427aed0c9aaf3c6fe4a9509'
      '75791a0bdbc7208d706563e1d05a85d31992d27a04d4b66e3417d196d18ac3a8810a177184b693a9fd9b14a49bcfd001'
      '870f95cfab7314f8833d0c1ce6648947375c2c2ad9bca1b8d08b27986f6241b680d6941957ec1b9a1c8659ae0bfb8d70'
      '7638c05c73da38844412558096db042b5610e799c3a5ddf893eda0ca5ef7937b866f049c2c6e7535c82d5a27f3ac06d3'
      '70e33da9c7296bc96b93e77dd4f71b61001c3d55b09991f1b1e114870702fcd6bd4dd71760b3eab114e18d9a53d11063'
      'fb89cf976cc255fddf55872273506cc536941676eceb0e5a09dec866d54d8604243ec7469efd2c98b74da01997de8bd6'
      'ab6a9e186f99f822bd0c3286234dea6d5cf97a1e6c85c5b8263573780ece96dcf16ebe77ac35917b3b2305221ef29d40'
      'f623db9695454f19c52b5ccaf09a4dd13cefe4536096d17c0b3d09e5096732f14d77c2d9b829c057e840d24440518884'
      '5d82a242cb46ca9dc12dca2ee63cd4cc73f0cfc2f9f0af1354688507c9016b7e6e088758bf8215eaaec9eedb9c3a501c'
      '163509e1af49ff24660d433c49e431d6e633f02d225e3d0b70632b2e30d78673016a59c401116a73d4ec62bd07ad3651'
      '263576d04001567740ccdacd85af7ed9dc4539faf62e233821789b5d5fef537d'
      ,
          radix: 16),
      e: BigInt.from(65537),
    ),
  ];

  /// DigestInfo of PKCS #1 v1.5 before the hash, by the number of the hash in OpenPGP.
  static const _info = {
    8: [0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01, 0x05, 0x00, 0x04, 0x20],
    10: [0x30, 0x51, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x03, 0x05, 0x00, 0x04, 0x40],
  };

  /// Whether [armored] is a signature of exactly [data] by one of [keys].
  static bool valid(List<int> data, String armored, {List<({BigInt n, BigInt e})>? keys}) {
    try {
      final packet = _packet(_unarmor(armored));
      // version, type, algorithm, hash, length of the signed subpackets
      if (packet[0] != 4 || packet[1] != 0 || packet[2] != 1) return false;
      final info = _info[packet[3]];
      if (info == null) return false;
      final signed = 6 + (packet[4] << 8 | packet[5]);
      var at = signed + 2 + (packet[signed] << 8 | packet[signed + 1]) + 2; // unsigned subpackets, left bits of the hash
      final bytes = (packet[at] << 8 | packet[at + 1]) + 7 >> 3;
      at += 2;
      final s = _number(packet.sublist(at, at + bytes));
      final input = [...data, ...packet.sublist(0, signed), 4, 0xff, 0, 0, signed >> 8, signed & 0xff];
      final hash = (packet[3] == 8 ? sha256 : sha512).convert(input).bytes;
      return (keys ?? release).any((key) {
        final length = key.n.bitLength + 7 >> 3, tail = info.length + hash.length;
        if (s >= key.n) return false;
        final expected = [0, 1, ...List.filled(length - tail - 3, 0xff), 0, ...info, ...hash];
        return s.modPow(key.e, key.n) == _number(expected);
      });
    } catch (_) {
      return false; // cut short or not a signature at all
    }
  }

  static BigInt _number(List<int> bytes) => bytes.fold(BigInt.zero, (n, b) => n << 8 | BigInt.from(b));

  static Uint8List _unarmor(String armored) {
    final lines = const LineSplitter().convert(armored.trim());
    if (lines.first != '-----BEGIN PGP SIGNATURE-----' || lines.last != '-----END PGP SIGNATURE-----') throw const FormatException('armor');
    // After the headers an empty line; the line with = is the CRC, which the signature makes needless.
    final body = lines.sublist(lines.indexOf('') + 1, lines.length - 1).where((l) => !l.startsWith('='));
    return base64.decode(body.join());
  }

  /// The body of the first packet, which has to be a signature. Both formats of the header.
  static Uint8List _packet(Uint8List b) {
    final first = b[0];
    var at = 1, length = 0;
    if (first & 0xc0 == 0x80 && (first >> 2 & 0x0f) == 2 && first & 3 < 3) {
      for (var i = 0; i < 1 << (first & 3); i++) {
        length = length << 8 | b[at++];
      }
    } else if (first == 0xc2) {
      final l = b[at++];
      if (l < 192) {
        length = l;
      } else if (l < 224) {
        length = (l - 192 << 8) + b[at++] + 192;
      } else {
        throw const FormatException('length');
      }
    } else {
      throw const FormatException('not a signature');
    }
    return b.sublist(at, at + length);
  }
}
