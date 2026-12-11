import 'dart:convert';

import 'package:xml/xml.dart';

import 'models.dart';
import 'text_utils.dart';

/// RSS 2.0 / RSS 1.0 (RDF) / Atom / JSON Feed を解析する。
class FeedParser {
  const FeedParser._();

  /// [body] がフィードらしい内容かを簡易判定する。
  static bool looksLikeFeed(String body) {
    final head = body.trimLeft();
    final sample = head.length > 2000 ? head.substring(0, 2000) : head;
    if (sample.startsWith('{')) return sample.contains('jsonfeed.org');
    return RegExp(r'<(rss|feed|rdf:RDF)[\s>]', caseSensitive: false)
        .hasMatch(sample);
  }

  /// フィードを解析する。解析できない場合は [FormatException]。
  static ParsedFeed parse(String body, {String? baseUrl}) {
    final trimmed = body.trimLeft();
    if (trimmed.startsWith('{')) return _parseJsonFeed(trimmed, baseUrl);

    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(trimmed);
    } on XmlException catch (e) {
      throw FormatException('XML として読み込めませんでした (${e.message})');
    }
    final root = doc.rootElement;
    switch (root.localName.toLowerCase()) {
      case 'rss':
        final channel = _child(root, 'channel');
        if (channel == null) throw const FormatException('channel 要素がありません');
        return _parseRss(channel, _children(channel, 'item'), baseUrl);
      case 'rdf':
        final channel = _child(root, 'channel');
        return _parseRss(channel ?? root, _children(root, 'item'), baseUrl);
      case 'feed':
        return _parseAtom(root, baseUrl);
      default:
        throw const FormatException('RSS / Atom フィードではありません');
    }
  }

  // ---------------------------------------------------------------- RSS

  static ParsedFeed _parseRss(
    XmlElement channel,
    Iterable<XmlElement> items,
    String? baseUrl,
  ) {
    final entries = <FeedEntry>[];
    for (final item in items) {
      final title = _text(_child(item, 'title'));
      final link = _resolve(
        baseUrl,
        _text(_child(item, 'link')).isNotEmpty
            ? _text(_child(item, 'link'))
            : item.getAttribute('rdf:about'),
      );
      final guid = _text(_child(item, 'guid'));
      final encoded = _text(_child(item, 'encoded'));
      final description = _text(_child(item, 'description'));
      final html = encoded.isNotEmpty ? encoded : description;
      final date = parseFeedDate(
        _firstText(item, const ['pubDate', 'date', 'published', 'updated']),
      );
      final summary = htmlToText(html);
      entries.add(
        FeedEntry(
          id: _entryId(guid, link, title, date),
          title: _titleOr(title, summary),
          link: link,
          summary: summary,
          published: date,
          imageUrl: _resolve(baseUrl, _rssImage(item) ?? firstImageInHtml(html)),
          author: _firstText(item, const ['creator', 'author']),
        ),
      );
    }
    return ParsedFeed(
      title: _text(_child(channel, 'title')),
      siteLink: _text(_child(channel, 'link')),
      entries: entries,
    );
  }

  static String? _rssImage(XmlElement item) {
    for (final el in item.descendantElements) {
      final name = el.localName;
      if (name == 'thumbnail' && el.getAttribute('url') != null) {
        return el.getAttribute('url');
      }
      if (name == 'content' &&
          el.getAttribute('url') != null &&
          (el.getAttribute('medium') == 'image' ||
              (el.getAttribute('type') ?? '').startsWith('image/'))) {
        return el.getAttribute('url');
      }
      if (name == 'enclosure' &&
          (el.getAttribute('type') ?? '').startsWith('image/')) {
        return el.getAttribute('url');
      }
      if (name == 'image' && el.getAttribute('href') != null) {
        return el.getAttribute('href');
      }
    }
    return null;
  }

  // --------------------------------------------------------------- Atom

  static ParsedFeed _parseAtom(XmlElement feed, String? baseUrl) {
    final entries = <FeedEntry>[];
    for (final entry in _children(feed, 'entry')) {
      final title = _text(_child(entry, 'title'));
      final link = _resolve(baseUrl, _atomLink(entry));
      final id = _text(_child(entry, 'id'));
      final content = _text(_child(entry, 'content'));
      final summaryRaw = _text(_child(entry, 'summary'));
      // YouTube などは media:group/media:description に本文がある
      final mediaDesc = _descText(entry, 'description');
      final html = content.isNotEmpty
          ? content
          : (summaryRaw.isNotEmpty ? summaryRaw : mediaDesc);
      final date = parseFeedDate(
        _firstText(entry, const ['published', 'updated', 'issued', 'modified']),
      );
      final summary = htmlToText(html);
      final author = _child(entry, 'author');
      entries.add(
        FeedEntry(
          id: _entryId(id, link, title, date),
          title: _titleOr(title, summary),
          link: link,
          summary: summary,
          published: date,
          imageUrl: _resolve(baseUrl, _rssImage(entry) ?? firstImageInHtml(html)),
          author: author == null ? null : _text(_child(author, 'name')),
        ),
      );
    }
    return ParsedFeed(
      title: _text(_child(feed, 'title')),
      siteLink: _atomLink(feed),
      entries: entries,
    );
  }

  static String? _atomLink(XmlElement el) {
    String? fallback;
    for (final link in _children(el, 'link')) {
      final rel = link.getAttribute('rel') ?? 'alternate';
      final href = link.getAttribute('href');
      if (href == null) continue;
      if (rel == 'alternate') return href;
      fallback ??= rel == 'self' ? null : href;
    }
    return fallback;
  }

  // ---------------------------------------------------------- JSON Feed

  static ParsedFeed _parseJsonFeed(String body, String? baseUrl) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw const FormatException('JSON として読み込めませんでした');
    }
    if (decoded is! Map<String, dynamic> || decoded['items'] is! List) {
      throw const FormatException('JSON Feed ではありません');
    }
    final entries = <FeedEntry>[];
    for (final raw in decoded['items'] as List) {
      if (raw is! Map<String, dynamic>) continue;
      final html = raw['content_html'] as String?;
      final summary = (raw['content_text'] as String?)?.trim() ??
          htmlToText(html ?? raw['summary'] as String?);
      final title = (raw['title'] as String?)?.trim() ?? '';
      final link = _resolve(baseUrl, raw['url'] as String?);
      final date = parseFeedDate(
        (raw['date_published'] ?? raw['date_modified']) as String?,
      );
      entries.add(
        FeedEntry(
          id: _entryId(raw['id']?.toString() ?? '', link, title, date),
          title: _titleOr(title, summary),
          link: link,
          summary: summary,
          published: date,
          imageUrl: _resolve(
            baseUrl,
            (raw['image'] ?? raw['banner_image']) as String? ??
                firstImageInHtml(html),
          ),
        ),
      );
    }
    return ParsedFeed(
      title: decoded['title'] as String?,
      siteLink: decoded['home_page_url'] as String?,
      entries: entries,
    );
  }

  // ------------------------------------------------------------ helpers

  static Iterable<XmlElement> _children(XmlElement el, String localName) =>
      el.childElements.where((c) => c.localName == localName);

  static XmlElement? _child(XmlElement el, String localName) {
    for (final c in el.childElements) {
      if (c.localName == localName) return c;
    }
    return null;
  }

  static String _text(XmlElement? el) => el?.innerText.trim() ?? '';

  static String? _firstText(XmlElement el, List<String> names) {
    for (final n in names) {
      final t = _text(_child(el, n));
      if (t.isNotEmpty) return t;
    }
    return null;
  }

  static String _descText(XmlElement el, String localName) {
    for (final d in el.descendantElements) {
      if (d.localName == localName) {
        final t = d.innerText.trim();
        if (t.isNotEmpty) return t;
      }
    }
    return '';
  }

  static String _titleOr(String title, String summary) {
    if (title.isNotEmpty) return htmlToText(title);
    final firstLine = summary.split('\n').first.trim();
    if (firstLine.isEmpty) return '(タイトルなし)';
    return firstLine.length > 80 ? '${firstLine.substring(0, 80)}…' : firstLine;
  }

  static String _entryId(
    String id,
    String? link,
    String title,
    DateTime? date,
  ) {
    if (id.isNotEmpty) return id;
    if (link != null && link.isNotEmpty) return link;
    return 'h${stableHash('$title|${date?.toIso8601String()}')}';
  }

  static String? _resolve(String? base, String? url) {
    if (url == null) return null;
    final u = url.trim();
    if (u.isEmpty) return null;
    if (base == null || u.startsWith('http://') || u.startsWith('https://')) {
      return u;
    }
    try {
      return Uri.parse(base).resolve(u).toString();
    } on FormatException {
      return u;
    }
  }
}
