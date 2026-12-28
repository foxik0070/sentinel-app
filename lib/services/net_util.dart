import 'dart:io';

/// True for a server address that sends the key and the password in clear text over a network:
/// plain `http://` to anything but the device itself.
bool isPlainHttpRemote(String url) {
  final u = Uri.tryParse(url.trim().contains('://') ? url.trim() : 'https://${url.trim()}');
  if (u == null || u.scheme != 'http') return false;
  final h = u.host.toLowerCase();
  return !(h == 'localhost' || h == '::1' || h.startsWith('127.') || h.isEmpty);
}

/// An address of the internet: only such a one can be checked and blocked.
bool isPublicAddress(String ip) {
  final a = InternetAddress.tryParse(ip);
  if (a == null || a.isLoopback || a.isLinkLocal || a.isMulticast) return false;
  final b = a.rawAddress;
  if (a.type == InternetAddressType.IPv6) return b[0] >= 0x20 && b[0] <= 0x3f;
  return !(b[0] == 0 || b[0] == 10 || b[0] >= 224 || b[0] == 192 && b[1] == 168 || b[0] == 172 && b[1] >= 16 && b[1] < 32 || b[0] == 100 && b[1] >= 64 && b[1] < 128);
}
