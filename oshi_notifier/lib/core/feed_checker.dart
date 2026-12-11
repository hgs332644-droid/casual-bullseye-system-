import 'dart:async';

import 'feed_http.dart';
import 'feed_parser.dart';
import 'keyword_filter.dart';
import 'models.dart';

/// 通知すべき新着。
class NewPost {
  const NewPost(this.account, this.item);

  final Account account;
  final TimelineItem item;
}

class CheckSummary {
  int checked = 0;
  int newItems = 0;
  int errors = 0;
  final List<NewPost> toNotify = [];
}

/// プレビュー用: フィードの各投稿とフィルタの判定結果。
class PreviewEntry {
  const PreviewEntry(this.entry, this.result);

  final FeedEntry entry;
  final FilterResult result;
}

/// フィードを巡回して新着を探す。Flutter に依存しないのでテスト可能。
class FeedChecker {
  FeedChecker(this.http);

  final FeedHttp http;

  /// 初回取得時にタイムラインへ入れる件数 (通知はしない)
  static const int initialBackfill = 10;

  /// これより古い投稿は新着でも通知しない
  static const Duration staleAfter = Duration(days: 3);

  /// 1 アカウントあたり 1 回の巡回で通知する最大件数
  static const int maxNotificationsPerAccount = 3;

  static const int _parallel = 4;

  /// すべての有効なアカウントを巡回し、[state] を更新する。
  Future<CheckSummary> checkAll({
    required List<Account> accounts,
    required AppSettings settings,
    required FeedState state,
    DateTime? now,
  }) async {
    final summary = CheckSummary();
    final queue = accounts.where((a) => a.enabled).toList();
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final a = queue.removeAt(0);
        await checkAccount(
          account: a,
          settings: settings,
          state: state,
          summary: summary,
          now: now,
        );
      }
    }

    await Future.wait(List.generate(_parallel, (_) => worker()));
    state.normalize(settings.maxItems);
    return summary;
  }

  /// 1 アカウント分を取得する。
  Future<void> checkAccount({
    required Account account,
    required AppSettings settings,
    required FeedState state,
    required CheckSummary summary,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now();
    final status = state.statusOf(account.id);
    summary.checked++;

    final url = account.effectiveFeedUrl(settings.rssHubBase);
    if (url == null || url.isEmpty) {
      status
        ..lastChecked = time
        ..lastError = 'フィード URL が設定されていません';
      summary.errors++;
      return;
    }
    if (status.feedUrl != url) {
      // 取得先が変わったら既読管理をリセット (過去の投稿を大量通知しないため)
      status
        ..feedUrl = url
        ..initialized = false
        ..etag = null
        ..lastModified = null;
    }

    final ParsedFeed feed;
    try {
      final res = await http.get(
        url,
        etag: status.initialized ? status.etag : null,
        lastModified: status.initialized ? status.lastModified : null,
      );
      status.lastChecked = time;
      if (res.notModified) {
        status
          ..lastError = null
          ..lastSuccess = time;
        return;
      }
      feed = FeedParser.parse(res.body, baseUrl: url);
      status
        ..etag = res.etag
        ..lastModified = res.lastModified;
    } on FetchException catch (e) {
      status
        ..lastChecked = time
        ..lastError = account.platform.viaRssHub && (e.statusCode ?? 0) >= 400
            ? '${e.message} — RSSHub 側でこのサービスが使えない可能性があります'
            : e.message;
      summary.errors++;
      return;
    } on FormatException catch (e) {
      status
        ..lastChecked = time
        ..lastError = 'フィードを読み込めませんでした (${e.message})';
      summary.errors++;
      return;
    }

    status
      ..lastSuccess = time
      ..lastError = null;
    if (feed.title != null && feed.title!.isNotEmpty) {
      status.feedTitle = feed.title;
    }

    final entries = [...feed.entries]
      ..sort((a, b) {
        final ad = a.published, bd = b.published;
        if (ad == null || bd == null) return 0;
        return bd.compareTo(ad);
      });

    final firstRun = !status.initialized;
    var backfilled = 0;
    final notifyCandidates = <TimelineItem>[];

    for (final e in entries) {
      if (status.seen.contains(e.id)) continue;
      status.markSeen(e.id);

      final result = evaluate(account, e);
      if (!result.passed) continue;

      final published = e.published ?? time;
      final stale = time.difference(published) > staleAfter;
      if (firstRun && backfilled >= initialBackfill) continue;

      final item = TimelineItem(
        key: '${account.id}|${e.id}',
        accountId: account.id,
        title: e.title,
        link: e.link,
        summary: e.summary.length > 400
            ? '${e.summary.substring(0, 400)}…'
            : e.summary,
        publishedAt: published,
        fetchedAt: time,
        imageUrl: e.imageUrl,
        read: firstRun || stale,
      );
      state.items.add(item);
      if (firstRun) {
        backfilled++;
      } else {
        summary.newItems++;
        if (!stale) notifyCandidates.add(item);
      }
    }
    status.initialized = true;

    if (settings.notificationsEnabled && account.notify) {
      for (final item in notifyCandidates.take(maxNotificationsPerAccount)) {
        summary.toNotify.add(NewPost(account, item));
      }
    }
  }

  /// 投稿がアカウントのフィルタを通過するか。
  static FilterResult evaluate(Account account, FeedEntry e) =>
      KeywordFilter.evaluate(
        title: e.title,
        body: e.summary,
        includes: account.includeKeywords,
        excludes: account.excludeKeywords,
        mode: account.includeMode,
        target: account.matchTarget,
      );

  /// 詳細設定画面用: 最新の投稿にフィルタを当てた結果を返す。
  Future<(ParsedFeed, List<PreviewEntry>)> preview(
    Account account,
    AppSettings settings,
  ) async {
    final url = account.effectiveFeedUrl(settings.rssHubBase);
    if (url == null) throw const FetchException('フィード URL が設定されていません');
    final res = await http.get(url);
    final feed = FeedParser.parse(res.body, baseUrl: url);
    return (
      feed,
      [for (final e in feed.entries.take(30)) PreviewEntry(e, evaluate(account, e))],
    );
  }
}
