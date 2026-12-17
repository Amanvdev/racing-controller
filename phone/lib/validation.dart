/// Returns an error message, or null when [s] (trimmed) is a dotted IPv4 address.
String? validateIp(String s) {
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(s.trim());
  if (m == null) return 'Enter an IPv4 address like 192.168.1.20';
  for (var i = 1; i <= 4; i++) {
    if (int.parse(m.group(i)!) > 255) return 'Each part must be 0-255';
  }
  return null;
}

/// Returns an error message, or null when [s] is a port in 1024-65535.
String? validatePort(String s) {
  final p = RegExp(r'^\d{1,5}$').hasMatch(s.trim()) ? int.parse(s.trim()) : null;
  if (p == null || p < 1024 || p > 65535) return 'Port must be 1024-65535';
  return null;
}

/// Parses exactly 4 digits (the code shown by the PC), or returns null.
int? parseToken(String s) {
  final t = s.trim();
  if (!RegExp(r'^[0-9]{4}$').hasMatch(t)) return null;
  return int.parse(t);
}
