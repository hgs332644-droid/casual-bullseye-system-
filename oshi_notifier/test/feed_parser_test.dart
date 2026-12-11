import 'package:flutter_test/flutter_test.dart';
import 'package:oshi_notifier/core/feed_parser.dart';
import 'package:oshi_notifier/core/text_utils.dart';

const rss2 = '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/"
     xmlns:media="http://search.yahoo.com/mrss/">
<channel>
  <title>推しのブログ</title>
  <link>https://blog.example.jp/</link>
  <item>
    <title>今夜20時からライブ配信！</title>
    <link>/entry/1</link>
    <guid isPermaLink="false">entry-1</guid>
    <pubDate>Wed, 10 Dec 2026 20:00:00 +0900</pubDate>
    <description><![CDATA[<p>みんな来てね&amp;よろしく<br>詳細は<a href="#">こちら</a></p><img src="https://img.example.jp/a.jpg">]]></description>
  </item>
  <item>
    <title><![CDATA[グッズ情報]]></title>
    <link>https://blog.example.jp/entry/2</link>
    <pubDate>Tue, 9 Dec 2026 12:00:00 GMT</pubDate>
    <media:thumbnail url="https://img.example.jp/b.jpg"/>
  </item>
</channel>
</rss>''';

const atomYouTube = '''<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns:yt="http://www.youtube.com/xml/schemas/2015" xmlns:media="http://search.yahoo.com/mrss/" xmlns="http://www.w3.org/2005/Atom">
 <title>Example Ch</title>
 <link rel="alternate" href="https://www.youtube.com/channel/UC0123456789abcdefghijkl"/>
 <entry>
  <id>yt:video:abc123</id>
  <title>【歌枠】クリスマスソング縛り</title>
  <link rel="alternate" href="https://www.youtube.com/watch?v=abc123"/>
  <published>2026-12-10T11:00:00+00:00</published>
  <updated>2026-12-10T12:00:00+00:00</updated>
  <media:group>
   <media:title>【歌枠】クリスマスソング縛り</media:title>
   <media:thumbnail url="https://i.ytimg.com/vi/abc123/hqdefault.jpg" width="480" height="360"/>
   <media:description>今日は歌います</media:description>
  </media:group>
 </entry>
</feed>''';

const rdf = '''<?xml version="1.0" encoding="UTF-8"?>
<rdf:RDF xmlns="http://purl.org/rss/1.0/" xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" xmlns:dc="http://purl.org/dc/elements/1.1/">
 <channel rdf:about="https://example.jp/"><title>RDF Feed</title></channel>
 <item rdf:about="https://example.jp/1">
  <title>RDF item</title>
  <link>https://example.jp/1</link>
  <dc:date>2026-12-01T09:00:00+09:00</dc:date>
 </item>
</rdf:RDF>''';

const jsonFeed = '''{
  "version": "https://jsonfeed.org/version/1.1",
  "title": "JSON",
  "items": [
    {"id": "1", "content_text": "タイトルの無い投稿です。本文がタイトルになります", "url": "https://example.com/1", "date_published": "2026-12-01T00:00:00Z"}
  ]
}''';

void main() {
  test('RSS 2.0', () {
    final f = FeedParser.parse(rss2, baseUrl: 'https://blog.example.jp/feed');
    expect(f.title, '推しのブログ');
    expect(f.entries, hasLength(2));
    final e = f.entries.first;
    expect(e.id, 'entry-1');
    expect(e.title, '今夜20時からライブ配信！');
    expect(e.link, 'https://blog.example.jp/entry/1');
    expect(e.summary, contains('みんな来てね&よろしく'));
    expect(e.summary, isNot(contains('<')));
    expect(e.published, DateTime.utc(2026, 12, 10, 11));
    expect(e.imageUrl, 'https://img.example.jp/a.jpg');
    // guid が無い場合は link を ID にする
    expect(f.entries[1].id, 'https://blog.example.jp/entry/2');
    expect(f.entries[1].title, 'グッズ情報');
    expect(f.entries[1].imageUrl, 'https://img.example.jp/b.jpg');
  });

  test('Atom (YouTube)', () {
    final f = FeedParser.parse(atomYouTube);
    expect(f.title, 'Example Ch');
    final e = f.entries.single;
    expect(e.id, 'yt:video:abc123');
    expect(e.link, 'https://www.youtube.com/watch?v=abc123');
    expect(e.summary, '今日は歌います');
    expect(e.imageUrl, 'https://i.ytimg.com/vi/abc123/hqdefault.jpg');
    expect(e.published, DateTime.utc(2026, 12, 10, 11));
  });

  test('RSS 1.0 (RDF)', () {
    final f = FeedParser.parse(rdf);
    expect(f.entries.single.title, 'RDF item');
    expect(f.entries.single.published, DateTime.utc(2026, 12, 1));
  });

  test('JSON Feed', () {
    final f = FeedParser.parse(jsonFeed);
    expect(f.entries.single.title, startsWith('タイトルの無い投稿'));
    expect(f.entries.single.link, 'https://example.com/1');
  });

  test('フィードでないものはエラー', () {
    expect(() => FeedParser.parse('<html><body>hi</body></html>'), throwsFormatException);
    expect(() => FeedParser.parse('not xml'), throwsFormatException);
    expect(FeedParser.looksLikeFeed(rss2), isTrue);
    expect(FeedParser.looksLikeFeed('<!DOCTYPE html><html>'), isFalse);
  });

  group('日付', () {
    test('RFC 822 のいろいろな形式', () {
      expect(parseFeedDate('Wed, 02 Oct 2002 13:00:00 GMT'), DateTime.utc(2002, 10, 2, 13));
      expect(parseFeedDate('2 Oct 2002 22:00 JST'), DateTime.utc(2002, 10, 2, 13));
      expect(parseFeedDate('Wed, 02 Oct 02 08:00:00 EST'), DateTime.utc(2002, 10, 2, 13));
      expect(parseFeedDate('Wed, 02 Oct 2002 15:00:00 +02:00'), DateTime.utc(2002, 10, 2, 13));
    });

    test('ISO 8601', () {
      expect(parseFeedDate('2026-12-10T20:00:00+09:00'), DateTime.utc(2026, 12, 10, 11));
      expect(parseFeedDate('2026-12-10T11:00:00Z'), DateTime.utc(2026, 12, 10, 11));
    });

    test('解析できない', () {
      expect(parseFeedDate(''), isNull);
      expect(parseFeedDate('someday'), isNull);
    });
  });

  test('相対時刻', () {
    final now = DateTime(2026, 12, 11, 12);
    expect(relativeTime(now.subtract(const Duration(seconds: 10)), now: now), 'たった今');
    expect(relativeTime(now.subtract(const Duration(minutes: 5)), now: now), '5分前');
    expect(relativeTime(now.subtract(const Duration(hours: 3)), now: now), '3時間前');
    expect(relativeTime(now.subtract(const Duration(days: 2)), now: now), '2日前');
  });
}
