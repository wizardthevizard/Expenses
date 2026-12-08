/// Recognises subscription / AutoPay payments (Spotify, Netflix…) so they can
/// be logged straight away and listed under Repeating payments → AutoPay.
library;

class Subs {
  Subs._();

  /// Merchants that only charge you for subscriptions.
  static const known = <String>[
    'spotify', 'netflix', 'youtube premium', 'youtube', 'google one', 'google play', 'icloud', 'apple media',
    'prime video', 'amazon prime', 'primevideo', 'hotstar', 'jiohotstar', 'disney', 'zee5', 'sonyliv', 'jiocinema',
    'jiosaavn', 'saavn', 'gaana', 'wynk', 'audible', 'kindle unlimited', 'chatgpt', 'openai', 'anthropic', 'claude.ai',
    'canva', 'adobe', 'xbox', 'playstation', 'linkedin premium', 'swiggy one', 'zomato gold', 'cult.fit', 'cultfit',
    'airtel xstream', 'discord', 'notion', 'github', 'duolingo', 'crunchyroll', 'apple music',
  ];

  static final _autopayWords = RegExp(r'auto\s?-?pay|mandate|e-?nach|standing instruction|\bsi\b|recurring', caseSensitive: false);

  static final _suffix = RegExp(
      r'\b(pvt|private|ltd|limited|llp|inc|corp|corporation|technologies|technology|tech|digital|services|service|media|entertainment|india|in|com|co|online|payments?)\b\.?',
      caseSensitive: false);

  /// "SPOTIFY INDIA PVT LTD" -> "Spotify"
  static String displayName(String raw) {
    var s = raw.replaceAll(RegExp(r'@.*$'), ''); // drop UPI handle
    s = s.replaceAll(RegExp(r'[^A-Za-z0-9 &.]'), ' ');
    s = s.replaceAll(_suffix, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) s = raw.trim();
    return s
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w.length <= 3 && w.toUpperCase() == w && w != 'ONE' ? w : w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
  }

  /// Key used to match the same merchant across SMS: first word, lower-case.
  static String key(String raw) {
    final d = displayName(raw).toLowerCase();
    return d.split(' ').first;
  }

  /// True for a debit that is (or looks like) an AutoPay / subscription charge.
  static bool isSubscription(String? counterparty, String body, {Iterable<String> knownKeys = const []}) {
    if (_autopayWords.hasMatch(body)) return true;
    final c = (counterparty ?? '').toLowerCase();
    if (c.isEmpty) return false;
    for (final k in known) {
      if (c.contains(k)) return true;
    }
    final k = key(c);
    return k.isNotEmpty && knownKeys.contains(k);
  }
}
