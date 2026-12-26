/// True for a server address that sends the key and the password in clear text over a network:
/// plain `http://` to anything but the device itself.
bool isPlainHttpRemote(String url) {
  final u = Uri.tryParse(url.trim().contains('://') ? url.trim() : 'https://${url.trim()}');
  if (u == null || u.scheme != 'http') return false;
  final h = u.host.toLowerCase();
  return !(h == 'localhost' || h == '::1' || h.startsWith('127.') || h.isEmpty);
}
