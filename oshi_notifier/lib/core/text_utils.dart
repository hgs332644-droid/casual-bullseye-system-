import 'package:html/parser.dart' as html_parser;

/// HTML をプレーンテキストに変換する。
String htmlToText(String? html) {
  if (html == null || html.isEmpty) return '';
  if (!html.contains('<') && !html.contains('&')) return html.trim();
  final withBreaks = html.replaceAll(
    RegExp(r'<\s*(br|/p|/div|/li|/h\d)\s*/?\s*>', caseSensitive: false),
    '\n',
  );
  final text = html_parser.parseFragment(withBreaks).text ?? '';
  return text
      .replaceAll(' ', ' ')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n')
      .trim();
}

/// HTML 内の最初の画像 URL を取り出す。
String? firstImageInHtml(String? html) {
  if (html == null) return null;
  final m = RegExp(
    r'''<img[^>]+src\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  ).firstMatch(html);
  return m?.group(1);
}

/// 文字列から安定したハッシュ値を作る (FNV-1a 32bit)。
int stableHash(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, //
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

const _zones = {
  'GMT': 0, 'UT': 0, 'UTC': 0, 'Z': 0, //
  'EST': -5, 'EDT': -4, 'CST': -6, 'CDT': -5,
  'MST': -7, 'MDT': -6, 'PST': -8, 'PDT': -7,
  'JST': 9, 'KST': 9, 'CET': 1, 'CEST': 2,
};

final _rfc822 = RegExp(
  r'^(?:[A-Za-z]{3,},?\s+)?(\d{1,2})\s+([A-Za-z]{3})[A-Za-z]*\.?\s+(\d{2,4})'
  r'(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?\s*([A-Za-z]+|[+-]\d{2}:?\d{2})?',
);

/// RSS (RFC 822) と Atom (ISO 8601) の日付を解析する。結果は UTC。
DateTime? parseFeedDate(String? raw) {
  if (raw == null) return null;
  final s = raw.trim();
  if (s.isEmpty) return null;

  final iso = DateTime.tryParse(s);
  if (iso != null) return iso.toUtc();

  final m = _rfc822.firstMatch(s);
  if (m == null) return null;
  final day = int.parse(m.group(1)!);
  final month = _months[m.group(2)!.toLowerCase()];
  if (month == null) return null;
  var year = int.parse(m.group(3)!);
  if (year < 100) year += year < 50 ? 2000 : 1900;
  final hour = int.tryParse(m.group(4) ?? '') ?? 0;
  final minute = int.tryParse(m.group(5) ?? '') ?? 0;
  final second = int.tryParse(m.group(6) ?? '') ?? 0;

  var offsetMinutes = 0;
  final zone = m.group(7);
  if (zone != null) {
    if (zone.startsWith('+') || zone.startsWith('-')) {
      final digits = zone.substring(1).replaceAll(':', '');
      final h = int.parse(digits.substring(0, 2));
      final mi = int.parse(digits.substring(2, 4));
      offsetMinutes = (h * 60 + mi) * (zone.startsWith('-') ? -1 : 1);
    } else {
      offsetMinutes = (_zones[zone.toUpperCase()] ?? 0) * 60;
    }
  }
  return DateTime.utc(year, month, day, hour, minute, second)
      .subtract(Duration(minutes: offsetMinutes));
}

/// 「3分前」のような相対時刻表記。
String relativeTime(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.isNegative || diff.inSeconds < 60) return 'たった今';
  if (diff.inMinutes < 60) return '${diff.inMinutes}分前';
  if (diff.inHours < 24) return '${diff.inHours}時間前';
  if (diff.inDays < 7) return '${diff.inDays}日前';
  final l = time.toLocal();
  final md = '${l.month}/${l.day}';
  return l.year == (now ?? DateTime.now()).year ? md : '${l.year}/$md';
}
