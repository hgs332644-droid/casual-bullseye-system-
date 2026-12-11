import 'models.dart';

/// フィルタ判定の結果。
class FilterResult {
  const FilterResult(this.passed, this.reason);

  final bool passed;

  /// 判定理由 (プレビュー表示用)
  final String reason;
}

/// アカウントごとの「含む / 含まない」キーワードフィルタ。
///
/// - 大文字小文字・全角半角・半角カナは区別しない
/// - `/正規表現/` の形式で書いたキーワードは正規表現として扱う
class KeywordFilter {
  const KeywordFilter._();

  static FilterResult evaluate({
    required String title,
    required String body,
    required List<String> includes,
    required List<String> excludes,
    IncludeMode mode = IncludeMode.any,
    MatchTarget target = MatchTarget.titleAndBody,
  }) {
    final text = normalize(
      target == MatchTarget.titleOnly || body.isEmpty ? title : '$title\n$body',
    ).trim();

    for (final kw in excludes) {
      if (_matches(text, kw)) {
        return FilterResult(false, '除外キーワード「$kw」を含む');
      }
    }

    final active = includes.where((k) => k.trim().isNotEmpty).toList();
    if (active.isEmpty) {
      return const FilterResult(true, 'フィルタなし');
    }

    final hits = active.where((k) => _matches(text, k)).toList();
    if (mode == IncludeMode.all) {
      if (hits.length == active.length) {
        return const FilterResult(true, 'すべてのキーワードを含む');
      }
      final missing = active.where((k) => !hits.contains(k)).join('」「');
      return FilterResult(false, '「$missing」を含まない');
    }
    if (hits.isNotEmpty) {
      return FilterResult(true, '「${hits.first}」を含む');
    }
    return const FilterResult(false, '指定キーワードを含まない');
  }

  static bool _matches(String normalizedText, String keyword) {
    final kw = keyword.trim();
    if (kw.isEmpty) return false;
    final regex = _asRegex(kw);
    if (regex != null) return regex.hasMatch(normalizedText);
    return normalizedText.contains(normalize(kw));
  }

  /// `/.../` の形式なら正規表現として解釈する。不正な正規表現は普通の文字列扱い。
  static RegExp? _asRegex(String kw) {
    if (kw.length < 3 || !kw.startsWith('/') || !kw.endsWith('/')) return null;
    try {
      return RegExp(
        kw.substring(1, kw.length - 1),
        caseSensitive: false,
        unicode: true,
      );
    } on FormatException {
      return null;
    }
  }

  /// 正規表現として有効かどうか (設定画面のバリデーション用)
  static String? validate(String keyword) {
    final kw = keyword.trim();
    if (kw.isEmpty) return 'キーワードを入力してください';
    if (kw.length >= 3 && kw.startsWith('/') && kw.endsWith('/')) {
      try {
        RegExp(kw.substring(1, kw.length - 1), unicode: true);
      } on FormatException catch (e) {
        return '正規表現が正しくありません: ${e.message}';
      }
    }
    return null;
  }

  // 半角カナ (U+FF61〜U+FF9D) に対応する全角文字
  static const String _halfKanaTable =
      '。「」、・ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテト'
      'ナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン';

  /// 比較用に文字列を正規化する。
  ///
  /// 全角英数記号→半角、全角スペース→半角、半角カナ→全角カナ (濁点合成)、
  /// 小文字化、連続する空白の圧縮を行う。
  static String normalize(String input) {
    final out = StringBuffer();
    final runes = input.runes.toList();
    for (var i = 0; i < runes.length; i++) {
      var c = runes[i];
      if (c >= 0xFF01 && c <= 0xFF5E) {
        c -= 0xFEE0; // 全角 ASCII
      } else if (c == 0x3000) {
        c = 0x20; // 全角スペース
      } else if (c >= 0xFF61 && c <= 0xFF9D) {
        c = _halfKanaTable.codeUnitAt(c - 0xFF61);
        final next = i + 1 < runes.length ? runes[i + 1] : 0;
        if (next == 0xFF9E && _canDakuten(c)) {
          c = c == 0x30A6 ? 0x30F4 : c + 1; // ｳﾞ→ヴ
          i++;
        } else if (next == 0xFF9F && _canHandakuten(c)) {
          c += 2;
          i++;
        }
      } else if (c == 0xFF9E) {
        c = 0x309B;
      } else if (c == 0xFF9F) {
        c = 0x309C;
      }
      out.writeCharCode(c);
    }
    return out
        .toString()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static bool _canDakuten(int c) =>
      c == 0x30A6 || // ウ
      (c >= 0x30AB && c <= 0x30C8 && c != 0x30C3) || // カ〜ト (ッ除く)
      _isHaRow(c);

  static bool _canHandakuten(int c) => _isHaRow(c);

  static bool _isHaRow(int c) =>
      c == 0x30CF || c == 0x30D2 || c == 0x30D5 || c == 0x30D8 || c == 0x30DB;
}
