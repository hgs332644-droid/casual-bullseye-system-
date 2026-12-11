import 'package:html/parser.dart' as html_parser;

import 'feed_http.dart';
import 'feed_parser.dart';
import 'platform_kind.dart';

/// URL の解析に失敗したときの例外。
class ResolveException implements Exception {
  const ResolveException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// アカウント URL から判明した取得方法。
class ResolvedSource {
  const ResolvedSource({
    required this.platform,
    required this.url,
    required this.suggestedName,
    this.feedUrl,
    this.rssHubPath,
    this.needsLookup = false,
  });

  final PlatformKind platform;

  /// 正規化したアカウント URL
  final String url;
  final String suggestedName;
  final String? feedUrl;
  final String? rssHubPath;

  /// フィード URL を求めるためにページの取得が必要か
  final bool needsLookup;

  ResolvedSource withFeed(
    String feedUrl, {
    PlatformKind? platform,
    String? suggestedName,
  }) => ResolvedSource(
    platform: platform ?? this.platform,
    url: url,
    suggestedName: suggestedName ?? this.suggestedName,
    feedUrl: feedUrl,
  );
}

/// アカウント URL → フィード URL の変換。
class SourceResolver {
  const SourceResolver._();

  static const _xReserved = {
    'home', 'explore', 'search', 'i', 'hashtag', 'notifications', //
    'messages', 'settings', 'intent', 'share', 'compose', 'login',
  };

  /// 入力を URL として正規化する。`@user@instance` 形式も受け付ける。
  static Uri normalizeInput(String input) {
    var s = input.trim().replaceAll(RegExp(r'''^[<"']+|[>"']+$'''), '');
    if (s.isEmpty) throw const ResolveException('URL を入力してください');

    // Fediverse のハンドル (@user@mastodon.social)
    final acct = RegExp(
      r'^@?([A-Za-z0-9_.\-]+)@([A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)+)$',
    ).firstMatch(s);
    if (acct != null) {
      s = 'https://${acct.group(2)}/@${acct.group(1)}';
    }

    if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*://').hasMatch(s)) {
      s = 'https://$s';
    }
    final Uri uri;
    try {
      uri = Uri.parse(s);
    } on FormatException {
      throw const ResolveException('URL の形式が正しくありません');
    }
    if (uri.host.isEmpty || !uri.host.contains('.')) {
      throw const ResolveException('URL の形式が正しくありません');
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw const ResolveException('http(s) の URL を入力してください');
    }
    return uri;
  }

  /// ネットワークを使わずに URL のパターンから判定する。
  static ResolvedSource resolveUrl(String input) {
    final uri = normalizeInput(input);
    final rawHost = uri.host.toLowerCase();
    final host = rawHost.replaceFirst(RegExp(r'^(www|m|mobile|sp)\.'), '');
    final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final first = seg.isNotEmpty ? seg[0] : '';
    final url = uri.toString();

    ResolvedSource hub(PlatformKind p, String path, String name) =>
        ResolvedSource(
          platform: p,
          url: url,
          rssHubPath: path,
          suggestedName: name,
        );
    ResolvedSource feed(PlatformKind p, String feedUrl, String name) =>
        ResolvedSource(
          platform: p,
          url: url,
          feedUrl: feedUrl,
          suggestedName: name,
        );
    ResolvedSource lookup(PlatformKind p, String name) => ResolvedSource(
      platform: p,
      url: url,
      suggestedName: name,
      needsLookup: true,
    );
    Never missing(String what) =>
        throw ResolveException('$what の URL を入力してください');

    // ---- YouTube
    if (host == 'youtube.com' || host == 'youtu.be' || host == 'music.youtube.com') {
      const base = 'https://www.youtube.com/feeds/videos.xml';
      if (first == 'channel' &&
          seg.length > 1 &&
          RegExp(r'^UC[\w-]{22}$').hasMatch(seg[1])) {
        return feed(PlatformKind.youtube, '$base?channel_id=${seg[1]}', seg[1]);
      }
      if (first == 'user' && seg.length > 1) {
        return feed(PlatformKind.youtube, '$base?user=${seg[1]}', seg[1]);
      }
      final list = uri.queryParameters['list'];
      if (first == 'playlist' && list != null) {
        return feed(PlatformKind.youtube, '$base?playlist_id=$list', list);
      }
      if (seg.isEmpty) missing('YouTube チャンネル');
      final name = first.startsWith('@')
          ? first
          : (first == 'c' && seg.length > 1 ? seg[1] : 'YouTube');
      return lookup(PlatformKind.youtube, name);
    }

    // ---- X (Twitter)
    if (host == 'x.com' || host == 'twitter.com') {
      final user = first.replaceFirst('@', '');
      if (user.isEmpty || _xReserved.contains(user.toLowerCase())) {
        missing('X のプロフィール');
      }
      return hub(PlatformKind.x, '/twitter/user/$user', '@$user');
    }

    // ---- Instagram
    if (host == 'instagram.com') {
      final user = first.replaceFirst('@', '');
      if (user.isEmpty || const {'p', 'reel', 'explore', 'stories'}.contains(user)) {
        missing('Instagram のプロフィール');
      }
      return hub(PlatformKind.instagram, '/instagram/user/$user', '@$user');
    }

    // ---- TikTok
    if (host == 'tiktok.com') {
      if (!first.startsWith('@')) missing('TikTok のプロフィール');
      return hub(PlatformKind.tiktok, '/tiktok/user/$first', first);
    }

    // ---- Twitch (配信開始の通知)
    if (host == 'twitch.tv') {
      if (first.isEmpty || first == 'directory' || first == 'videos') {
        missing('Twitch チャンネル');
      }
      return hub(PlatformKind.twitch, '/twitch/live/$first', first);
    }

    // ---- Threads
    if (host == 'threads.net' || host == 'threads.com') {
      if (!first.startsWith('@')) missing('Threads のプロフィール');
      return hub(PlatformKind.threads, '/threads/${first.substring(1)}', first);
    }

    // ---- Bluesky (公式 RSS)
    if (host == 'bsky.app') {
      if (first != 'profile' || seg.length < 2) missing('Bluesky のプロフィール');
      return feed(
        PlatformKind.bluesky,
        'https://bsky.app/profile/${seg[1]}/rss',
        '@${seg[1]}',
      );
    }

    // ---- note
    if (host == 'note.com' || host == 'note.mu') {
      if (first.isEmpty) missing('note のクリエイターページ');
      return feed(PlatformKind.note, 'https://note.com/$first/rss', first);
    }

    // ---- アメブロ
    if (host == 'ameblo.jp' || host == 's.ameblo.jp') {
      if (first.isEmpty) missing('アメブロのブログ');
      return feed(
        PlatformKind.ameblo,
        'https://rssblog.ameba.jp/$first/rss20.xml',
        first,
      );
    }

    // ---- ニコニコ動画
    if (host == 'nicovideo.jp') {
      if (first == 'user' && seg.length > 1) {
        return feed(
          PlatformKind.niconico,
          'https://www.nicovideo.jp/user/${seg[1]}/video?rss=2.0',
          'user/${seg[1]}',
        );
      }
      if (first == 'mylist' && seg.length > 1) {
        return feed(
          PlatformKind.niconico,
          'https://www.nicovideo.jp/mylist/${seg[1]}?rss=2.0',
          'mylist/${seg[1]}',
        );
      }
      return lookup(PlatformKind.niconico, 'ニコニコ');
    }

    // ---- pixiv
    if (host == 'pixiv.net') {
      final i = seg.indexOf('users');
      if (i < 0 || i + 1 >= seg.length) missing('pixiv のユーザーページ');
      return hub(PlatformKind.pixiv, '/pixiv/user/${seg[i + 1]}', 'pixiv ${seg[i + 1]}');
    }

    // ---- pixivFANBOX
    if (host.endsWith('.fanbox.cc') || host == 'fanbox.cc') {
      final creator = host == 'fanbox.cc'
          ? first.replaceFirst('@', '')
          : host.substring(0, host.length - '.fanbox.cc'.length);
      if (creator.isEmpty) missing('FANBOX のクリエイターページ');
      return hub(PlatformKind.fanbox, '/fanbox/$creator', creator);
    }

    // ---- Fantia
    if (host == 'fantia.jp') {
      if (first != 'fanclubs' || seg.length < 2) missing('Fantia のファンクラブ');
      return hub(PlatformKind.fantia, '/fantia/user/${seg[1]}', 'Fantia ${seg[1]}');
    }

    // ---- bilibili
    if (host == 'space.bilibili.com') {
      if (first.isEmpty) missing('bilibili の個人ページ');
      return hub(PlatformKind.bilibili, '/bilibili/user/dynamic/$first', first);
    }

    // ---- Weibo
    if (host == 'weibo.com' || host == 'weibo.cn') {
      final uid = first == 'u' && seg.length > 1 ? seg[1] : first;
      if (!RegExp(r'^\d+$').hasMatch(uid)) missing('Weibo のユーザー (数字 ID)');
      return hub(PlatformKind.weibo, '/weibo/user/$uid', uid);
    }

    // ---- Reddit
    if (host == 'reddit.com' || host == 'old.reddit.com') {
      if (first == 'r' && seg.length > 1) {
        return feed(
          PlatformKind.reddit,
          'https://www.reddit.com/r/${seg[1]}/.rss',
          'r/${seg[1]}',
        );
      }
      if ((first == 'user' || first == 'u') && seg.length > 1) {
        return feed(
          PlatformKind.reddit,
          'https://www.reddit.com/user/${seg[1]}/submitted.rss',
          'u/${seg[1]}',
        );
      }
      missing('Reddit のユーザー / サブレディット');
    }

    // ---- GitHub
    if (host == 'github.com') {
      if (first.isEmpty) missing('GitHub のユーザー');
      if (seg.length >= 2) {
        return feed(
          PlatformKind.github,
          'https://github.com/$first/${seg[1]}/releases.atom',
          '$first/${seg[1]}',
        );
      }
      return feed(PlatformKind.github, 'https://github.com/$first.atom', first);
    }

    // ---- Tumblr
    if (host.endsWith('.tumblr.com')) {
      return feed(PlatformKind.blog, 'https://$host/rss', host.split('.').first);
    }

    // ---- Medium
    if (host == 'medium.com' && first.startsWith('@')) {
      return feed(PlatformKind.blog, 'https://medium.com/feed/$first', first);
    }

    // ---- Mastodon / Misskey などの Fediverse (/@user)
    if (first.startsWith('@') && first.length > 1 && seg.length == 1) {
      final handle = first.substring(1);
      final parts = handle.split('@');
      // 他サーバーのユーザー (/@user@other.server) はそのサーバーの RSS を使う
      final instance = parts.length == 2 ? parts[1] : rawHost;
      final user = parts[0];
      return feed(
        PlatformKind.fediverse,
        'https://$instance/@$user.rss',
        '@$user@$instance',
      );
    }

    // ---- フィードの URL が直接入力された
    final lowerPath = uri.path.toLowerCase();
    if (RegExp(r'(\.(xml|rss|atom|rdf)|/(feed|rss|atom)/?)$').hasMatch(lowerPath) ||
        uri.queryParameters.containsKey('feed')) {
      return feed(PlatformKind.rss, url, host);
    }

    // ---- その他 (ページからフィードを探す)
    return lookup(PlatformKind.blog, host);
  }

  /// URL を解析し、必要ならページを取得してフィード URL を探す。
  static Future<ResolvedSource> resolve(String input, FeedHttp http) async {
    final r = resolveUrl(input);
    if (!r.needsLookup) return r;

    if (r.platform == PlatformKind.youtube) {
      final page = await http.get(r.url, html: true);
      final id = extractYouTubeChannelId(page.body);
      if (id == null) {
        throw const ResolveException('YouTube チャンネルの ID を取得できませんでした');
      }
      return r.withFeed(
        'https://www.youtube.com/feeds/videos.xml?channel_id=$id',
        suggestedName: _pageTitle(page.body, suffix: ' - YouTube') ?? r.suggestedName,
      );
    }

    final page = await http.get(r.url, html: true);
    if (FeedParser.looksLikeFeed(page.body)) {
      return r.withFeed(r.url, platform: PlatformKind.rss);
    }
    final name = _pageTitle(page.body) ?? r.suggestedName;
    final found = discoverFeeds(page.body, baseUrl: r.url);
    if (found.isNotEmpty) {
      return r.withFeed(found.first, suggestedName: name);
    }

    // よくあるフィードの場所を順に試す
    final base = Uri.parse(r.url);
    for (final path in const ['/feed', '/rss', '/feed.xml', '/rss.xml', '/atom.xml', '/index.xml']) {
      final candidate = base.resolve(path).toString();
      try {
        final res = await http.get(candidate);
        if (FeedParser.looksLikeFeed(res.body)) {
          return r.withFeed(candidate, suggestedName: name);
        }
      } on FetchException {
        // 次の候補へ
      }
    }
    throw const ResolveException(
      'このページからフィードが見つかりませんでした。'
      '詳細設定でフィード URL を直接指定することもできます。',
    );
  }

  /// YouTube のページから UC で始まるチャンネル ID を取り出す。
  static String? extractYouTubeChannelId(String html) {
    const id = r'(UC[\w-]{22})';
    final patterns = [
      RegExp('feeds/videos\\.xml\\?channel_id=$id'),
      RegExp('<link rel="canonical" href="https://www\\.youtube\\.com/channel/$id"'),
      RegExp('"externalId":"$id"'),
      RegExp('<meta itemprop="(?:identifier|channelId)" content="$id"'),
      RegExp('"channelId":"$id"'),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(html);
      if (m != null) return m.group(1);
    }
    return null;
  }

  /// HTML の `<link rel="alternate">` からフィード URL を探す。
  static List<String> discoverFeeds(String html, {required String baseUrl}) {
    final doc = html_parser.parse(html);
    final base = Uri.parse(baseUrl);
    final main = <String>[];
    final comments = <String>[];
    for (final link in doc.querySelectorAll('link')) {
      final rel = (link.attributes['rel'] ?? '').toLowerCase().split(RegExp(r'\s+'));
      final type = (link.attributes['type'] ?? '').toLowerCase();
      final href = link.attributes['href'];
      if (!rel.contains('alternate') || href == null || href.isEmpty) continue;
      if (!const {
        'application/rss+xml',
        'application/atom+xml',
        'application/feed+json',
        'application/rdf+xml',
      }.contains(type)) {
        continue;
      }
      final title = (link.attributes['title'] ?? '').toLowerCase();
      final resolved = base.resolve(href).toString();
      if (title.contains('comment') || title.contains('コメント')) {
        comments.add(resolved);
      } else {
        main.add(resolved);
      }
    }
    return [...main, ...comments];
  }

  static String? _pageTitle(String html, {String suffix = ''}) {
    final doc = html_parser.parse(html);
    final og = doc
        .querySelector('meta[property="og:title"]')
        ?.attributes['content']
        ?.trim();
    var t = (og != null && og.isNotEmpty) ? og : doc.querySelector('title')?.text.trim();
    if (t == null || t.isEmpty) return null;
    if (suffix.isNotEmpty && t.endsWith(suffix)) {
      t = t.substring(0, t.length - suffix.length).trim();
    }
    return t;
  }
}
