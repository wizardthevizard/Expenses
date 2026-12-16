/// Money helpers. All amounts are stored as integer paise.
library;

/// Formats paise as Indian rupees, e.g. 12500000 -> "₹1,25,000".
/// Paise are shown only when non-zero (or when [alwaysPaise] is true).
String inr(int paise, {bool sign = false, bool symbol = true, bool alwaysPaise = false}) {
  final neg = paise < 0;
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final p = abs % 100;
  final grouped = groupIndian(rupees);
  final frac = (p != 0 || alwaysPaise) ? '.${p.toString().padLeft(2, '0')}' : '';
  final s = sign ? (neg ? '−' : '+') : (neg ? '−' : '');
  return '$s${symbol ? '₹' : ''}$grouped$frac';
}

/// 1234567 -> "12,34,567"
String groupIndian(int n) {
  final s = n.toString();
  if (s.length <= 3) return s;
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$last3';
}

/// Compact form for charts: 2980 rupees -> "2.9k", 125000 -> "1.2L".
String inrCompact(int paise) {
  final r = paise / 100;
  if (r.abs() >= 100000) return '₹${(r / 100000).toStringAsFixed(1)}L';
  if (r.abs() >= 1000) return '₹${(r / 1000).toStringAsFixed(1)}k';
  return '₹${r.round()}';
}

/// Parses "1,250.50" or "1250" into paise. Returns null if not a number.
int? parsePaise(String raw) {
  final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
  if (cleaned.isEmpty) return null;
  final v = double.tryParse(cleaned);
  if (v == null || v.isNaN || v.isInfinite) return null;
  return (v * 100).round();
}

/// Evaluates a simple keypad expression like "120+45-5.5" into paise.
/// Only + and - are supported. Returns null if invalid.
int? evalExpression(String expr) {
  final e = expr.replaceAll(' ', '').replaceAll('−', '-');
  if (e.isEmpty) return null;
  final tokens = RegExp(r'([+-]?)(\d+(?:\.\d{0,2})?)').allMatches(e).toList();
  if (tokens.isEmpty) return null;
  // Ensure the whole string is consumed by the tokens.
  final consumed = tokens.map((m) => m.group(0)!).join();
  if (consumed != e) return null;
  var total = 0;
  for (final m in tokens) {
    final v = parsePaise(m.group(2)!);
    if (v == null) return null;
    total += m.group(1) == '-' ? -v : v;
  }
  return total;
}

/// Same value as Java/Kotlin `String.hashCode()`, so Dart and the SMS receiver
/// can agree on a key for a message.
String javaHash(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = (31 * h + c) & 0xFFFFFFFF;
  }
  return (h >= 0x80000000 ? h - 0x100000000 : h).toString();
}
