import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oshi_notifier/core/feed_http.dart';
import 'package:oshi_notifier/core/platform_kind.dart';
import 'package:oshi_notifier/core/source_resolver.dart';

void main() {
  ResolvedSource r(String url) => SourceResolver.resolveUrl(url);

  group('公式フィード', () {
    test('YouTube channel ID', () {
      final s = r('https://www.youtube.com/channel/UCxxxxxxxxxxxxxxxxxxxxxx/videos');
      expect(s.platform, PlatformKind.youtube);
      expect(
        s.feedUrl,
        'https://www.youtube.com/feeds/videos.xml?channel_id=UCxxxxxxxxxxxxxxxxxxxxxx',
      );
    });

    test('YouTube @handle はページ取得が必要', () {
      final s = r('youtube.com/@example');
      expect(s.needsLookup, isTrue);
      expect(s.suggestedName, '@example');
    });

    test('Bluesky', () {
      final s = r('https://bsky.app/profile/example.bsky.social');
      expect(s.platform, PlatformKind.bluesky);
      expect(s.feedUrl, 'https://bsky.app/profile/example.bsky.social/rss');
    });

    test('note / アメブロ / ニコニコ', () {
      expect(r('https://note.com/someone').feedUrl, 'https://note.com/someone/rss');
      expect(
        r('https://ameblo.jp/someone-blog/').feedUrl,
        'https://rssblog.ameba.jp/someone-blog/rss20.xml',
      );
      expect(
        r('https://www.nicovideo.jp/user/12345').feedUrl,
        'https://www.nicovideo.jp/user/12345/video?rss=2.0',
      );
    });

    test('Mastodon / Misskey', () {
      final s = r('https://mastodon.social/@someone');
      expect(s.platform, PlatformKind.fediverse);
      expect(s.feedUrl, 'https://mastodon.social/@someone.rss');
      expect(r('@user@misskey.io').feedUrl, 'https://misskey.io/@user.rss');
      expect(
        r('https://mastodon.social/@user@fedibird.com').feedUrl,
        'https://fedibird.com/@user.rss',
      );
    });

    test('Reddit / GitHub', () {
      expect(r('https://www.reddit.com/r/flutter').feedUrl, 'https://www.reddit.com/r/flutter/.rss');
      expect(r('github.com/octocat').feedUrl, 'https://github.com/octocat.atom');
    });

    test('フィード URL を直接入力', () {
      final s = r('https://example.com/blog/feed.xml');
      expect(s.platform, PlatformKind.rss);
      expect(s.feedUrl, 'https://example.com/blog/feed.xml');
    });
  });

  group('RSSHub 経由', () {
    test('X / Twitter', () {
      expect(r('https://x.com/someone').rssHubPath, '/twitter/user/someone');
      expect(r('https://twitter.com/someone/status/1').rssHubPath, '/twitter/user/someone');
      expect(() => r('https://x.com/home'), throwsA(isA<ResolveException>()));
    });

    test('Instagram / TikTok / Twitch / Threads', () {
      expect(r('https://www.instagram.com/someone/').rssHubPath, '/instagram/user/someone');
      expect(r('https://www.tiktok.com/@someone').rssHubPath, '/tiktok/user/@someone');
      expect(r('https://www.twitch.tv/someone').rssHubPath, '/twitch/live/someone');
      expect(r('https://www.threads.net/@someone').rssHubPath, '/threads/someone');
    });

    test('pixiv / FANBOX / Fantia', () {
      expect(r('https://www.pixiv.net/users/123').rssHubPath, '/pixiv/user/123');
      expect(r('https://www.pixiv.net/en/users/123').rssHubPath, '/pixiv/user/123');
      expect(r('https://someone.fanbox.cc/').rssHubPath, '/fanbox/someone');
      expect(r('https://fantia.jp/fanclubs/42').rssHubPath, '/fantia/user/42');
    });
  });

  group('入力チェック', () {
    test('空や不正な URL', () {
      expect(() => r(''), throwsA(isA<ResolveException>()));
      expect(() => r('not a url'), throwsA(isA<ResolveException>()));
      expect(() => r('ftp://example.com'), throwsA(isA<ResolveException>()));
    });
  });

  group('ページからの検出', () {
    test('YouTube のチャンネル ID を抽出', () {
      const html =
          '<link rel="canonical" href="https://www.youtube.com/channel/UCabcdefghijklmnopqrstuv">';
      expect(SourceResolver.extractYouTubeChannelId(html), 'UCabcdefghijklmnopqrstuv');
    });

    test('<link rel="alternate"> からフィードを見つける (コメントは後回し)', () {
      const html = '''
<html><head>
<link rel="alternate" type="application/rss+xml" title="コメント" href="/comments/feed">
<link rel="alternate" type="application/atom+xml" title="Blog" href="/atom.xml">
</head></html>''';
      expect(
        SourceResolver.discoverFeeds(html, baseUrl: 'https://blog.example.com/'),
        ['https://blog.example.com/atom.xml', 'https://blog.example.com/comments/feed'],
      );
    });

    test('resolve: YouTube @handle をチャンネルのフィードに変換', () async {
      final client = MockClient((req) async {
        expect(req.url.toString(), 'https://youtube.com/@example');
        return http.Response(
          '<html><head><title>Example Ch - YouTube</title>'
          '<link rel="alternate" type="application/rss+xml" title="RSS" '
          'href="https://www.youtube.com/feeds/videos.xml?channel_id=UC0123456789abcdefghijkl">'
          '</head></html>',
          200,
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      });
      final s = await SourceResolver.resolve('youtube.com/@example', FeedHttp(client: client));
      expect(
        s.feedUrl,
        'https://www.youtube.com/feeds/videos.xml?channel_id=UC0123456789abcdefghijkl',
      );
      expect(s.suggestedName, 'Example Ch');
    });

    test('resolve: ブログのページからフィードを自動検出', () async {
      final client = MockClient((req) async => http.Response(
        '<html><head><title>推しブログ</title>'
        '<link rel="alternate" type="application/rss+xml" href="/rss"></head></html>',
        200,
        headers: {'content-type': 'text/html; charset=utf-8'},
      ));
      final s = await SourceResolver.resolve('https://oshi.example.jp/', FeedHttp(client: client));
      expect(s.platform, PlatformKind.blog);
      expect(s.feedUrl, 'https://oshi.example.jp/rss');
      expect(s.suggestedName, '推しブログ');
    });
  });
}
