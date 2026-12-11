import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oshi_notifier/core/feed_checker.dart';
import 'package:oshi_notifier/core/feed_http.dart';
import 'package:oshi_notifier/core/models.dart';
import 'package:oshi_notifier/core/platform_kind.dart';

String rss(List<(String id, String title, DateTime date)> items) {
  String rfc(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final u = d.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${days[u.weekday - 1]}, ${two(u.day)} ${months[u.month - 1]} ${u.year} '
        '${two(u.hour)}:${two(u.minute)}:${two(u.second)} GMT';
  }

  return '<rss version="2.0"><channel><title>Feed</title>'
      '${items.map((i) => '<item><guid>${i.$1}</guid><title>${i.$2}</title>'
          '<link>https://example.com/${i.$1}</link><pubDate>${rfc(i.$3)}</pubDate></item>').join()}'
      '</channel></rss>';
}

void main() {
  final now = DateTime.utc(2026, 12, 11, 12);
  late String body;
  late int requests;
  late FeedChecker checker;

  setUp(() {
    requests = 0;
    checker = FeedChecker(
      FeedHttp(
        client: MockClient((req) async {
          requests++;
          if (req.url.host == 'down.example.com') return http.Response('oops', 500);
          return http.Response.bytes(
            utf8.encode(body),
            200,
            headers: {'content-type': 'application/rss+xml; charset=utf-8', 'etag': '"v1"'},
          );
        }),
      ),
    );
  });

  Account account({
    List<String> inc = const [],
    List<String> exc = const [],
    bool notify = true,
    String feed = 'https://example.com/feed',
  }) => Account(
    id: 'a1',
    url: 'https://example.com',
    name: '推し',
    platform: PlatformKind.blog,
    feedUrl: feed,
    includeKeywords: inc,
    excludeKeywords: exc,
    notify: notify,
    createdAt: now,
  );

  Future<CheckSummary> run(Account a, FeedState state, {AppSettings? settings, DateTime? at}) =>
      checker.checkAll(
        accounts: [a],
        settings: settings ?? const AppSettings(),
        state: state,
        now: at ?? now,
      );

  test('初回は既存の投稿を通知せず、既読としてタイムラインに入れる', () async {
    body = rss([
      ('1', '過去の投稿A', now.subtract(const Duration(hours: 5))),
      ('2', '過去の投稿B', now.subtract(const Duration(hours: 2))),
    ]);
    final state = FeedState();
    final s = await run(account(), state);
    expect(s.toNotify, isEmpty);
    expect(state.items, hasLength(2));
    expect(state.items.every((i) => i.read), isTrue);
    expect(state.statusOf('a1').initialized, isTrue);
    // 新しい順
    expect(state.items.first.title, '過去の投稿B');
  });

  test('2回目以降の新着だけ通知する', () async {
    final state = FeedState();
    body = rss([('1', '過去', now.subtract(const Duration(hours: 5)))]);
    await run(account(), state);

    body = rss([
      ('2', 'ライブ配信のお知らせ', now.subtract(const Duration(minutes: 3))),
      ('1', '過去', now.subtract(const Duration(hours: 5))),
    ]);
    final s = await run(account(), state);
    expect(s.newItems, 1);
    expect(s.toNotify.single.item.title, 'ライブ配信のお知らせ');
    expect(s.toNotify.single.item.read, isFalse);

    // 同じ内容なら再通知しない
    final again = await run(account(), state);
    expect(again.toNotify, isEmpty);
    expect(state.items, hasLength(2));
  });

  test('キーワードフィルタ (含む / 含まない) を通知に適用する', () async {
    final state = FeedState();
    final a = account(inc: ['ライブ', '配信'], exc: ['切り抜き']);
    body = rss([('0', '過去', now.subtract(const Duration(days: 1)))]);
    await run(a, state);

    body = rss([
      ('1', '今夜ライブ', now),
      ('2', 'ご飯たべた', now),
      ('3', 'ライブの切り抜き', now),
      ('4', '配信告知', now),
    ]);
    final s = await run(a, state);
    expect(s.toNotify.map((p) => p.item.title), unorderedEquals(['今夜ライブ', '配信告知']));
    // フィルタに合わない投稿はタイムラインにも入れない
    expect(state.items.map((i) => i.title), isNot(contains('ご飯たべた')));
  });

  test('通知オフのアカウントは集めるだけ', () async {
    final state = FeedState();
    body = rss([('0', '過去', now)]);
    await run(account(notify: false), state);
    body = rss([('1', '新着', now), ('0', '過去', now)]);
    final s = await run(account(notify: false), state);
    expect(s.newItems, 1);
    expect(s.toNotify, isEmpty);
  });

  test('古すぎる新着は通知しない', () async {
    final state = FeedState();
    body = rss([('0', '過去', now)]);
    await run(account(), state);
    body = rss([('old', '1週間前の投稿', now.subtract(const Duration(days: 7))), ('0', '過去', now)]);
    final s = await run(account(), state);
    expect(s.toNotify, isEmpty);
    expect(state.items.firstWhere((i) => i.title == '1週間前の投稿').read, isTrue);
  });

  test('1回の通知は最大3件まで', () async {
    final state = FeedState();
    body = rss([('0', '過去', now)]);
    await run(account(), state);
    body = rss([for (var i = 1; i <= 6; i++) ('$i', '新着$i', now)]);
    final s = await run(account(), state);
    expect(s.newItems, 6);
    expect(s.toNotify, hasLength(FeedChecker.maxNotificationsPerAccount));
  });

  test('取得エラーは状態に記録する', () async {
    final state = FeedState();
    final s = await run(account(feed: 'https://down.example.com/feed'), state);
    expect(s.errors, 1);
    expect(state.statusOf('a1').lastError, contains('500'));
  });

  test('フィード URL が変わったら初回扱いに戻る', () async {
    final state = FeedState();
    body = rss([('1', 'A', now)]);
    await run(account(), state);
    body = rss([('x', '別フィードの投稿', now)]);
    final s = await run(account(feed: 'https://example.com/other'), state);
    expect(s.toNotify, isEmpty);
  });

  test('RSSHub のパスは設定の URL と結合する', () {
    final a = Account(
      id: 'x',
      url: 'https://x.com/someone',
      name: 'someone',
      platform: PlatformKind.x,
      rssHubPath: '/twitter/user/someone',
      createdAt: now,
    );
    expect(a.effectiveFeedUrl('https://hub.example.com/'), 'https://hub.example.com/twitter/user/someone');
    expect(
      a.copyWith(feedUrlOverride: 'https://my.example/feed').effectiveFeedUrl('https://hub.example.com'),
      'https://my.example/feed',
    );
  });

  test('状態の保存・復元 (JSON)', () async {
    final state = FeedState();
    body = rss([('1', 'A', now)]);
    await run(account(), state);
    final restored = FeedState.fromJson(state.toJson());
    expect(restored.items.single.title, 'A');
    expect(restored.statusOf('a1').seen, contains('1'));
    expect(restored.statusOf('a1').etag, '"v1"');
    expect(requests, greaterThan(0));
  });
}
