import 'dart:collection';

import 'platform_kind.dart';

/// 「含むキーワード」の判定方法。
enum IncludeMode {
  /// いずれか 1 つでも含めば通知
  any,

  /// すべて含む場合だけ通知
  all,
}

/// キーワードを照合する範囲。
enum MatchTarget { titleOnly, titleAndBody }

/// 登録された推しアカウント 1 件分の設定。
class Account {
  const Account({
    required this.id,
    required this.url,
    required this.name,
    required this.platform,
    this.feedUrl,
    this.rssHubPath,
    this.feedUrlOverride,
    this.includeKeywords = const [],
    this.excludeKeywords = const [],
    this.includeMode = IncludeMode.any,
    this.matchTarget = MatchTarget.titleAndBody,
    this.enabled = true,
    this.notify = true,
    required this.createdAt,
  });

  final String id;

  /// ユーザーが登録したアカウント URL
  final String url;
  final String name;
  final PlatformKind platform;

  /// 公式フィードの URL (RSSHub を使わない場合)
  final String? feedUrl;

  /// RSSHub のルート (例: `/twitter/user/foo`)。設定の RSSHub URL と結合して使う。
  final String? rssHubPath;

  /// 詳細設定で手動指定されたフィード URL (最優先)
  final String? feedUrlOverride;

  final List<String> includeKeywords;
  final List<String> excludeKeywords;
  final IncludeMode includeMode;
  final MatchTarget matchTarget;

  /// false の場合は取得自体を止める
  final bool enabled;

  /// false の場合はタイムラインに集めるだけで通知しない
  final bool notify;
  final DateTime createdAt;

  bool get hasFilter =>
      includeKeywords.isNotEmpty || excludeKeywords.isNotEmpty;

  /// 実際に取得するフィードの URL。
  String? effectiveFeedUrl(String rssHubBase) {
    final override = feedUrlOverride?.trim();
    if (override != null && override.isNotEmpty) return override;
    if (rssHubPath != null && rssHubPath!.isNotEmpty) {
      final base = rssHubBase.trim().replaceAll(RegExp(r'/+$'), '');
      return '$base$rssHubPath';
    }
    return feedUrl;
  }

  Account copyWith({
    String? url,
    String? name,
    PlatformKind? platform,
    String? feedUrl,
    String? rssHubPath,
    String? feedUrlOverride,
    bool clearFeedUrlOverride = false,
    List<String>? includeKeywords,
    List<String>? excludeKeywords,
    IncludeMode? includeMode,
    MatchTarget? matchTarget,
    bool? enabled,
    bool? notify,
  }) {
    return Account(
      id: id,
      url: url ?? this.url,
      name: name ?? this.name,
      platform: platform ?? this.platform,
      feedUrl: feedUrl ?? this.feedUrl,
      rssHubPath: rssHubPath ?? this.rssHubPath,
      feedUrlOverride: clearFeedUrlOverride
          ? null
          : (feedUrlOverride ?? this.feedUrlOverride),
      includeKeywords: includeKeywords ?? this.includeKeywords,
      excludeKeywords: excludeKeywords ?? this.excludeKeywords,
      includeMode: includeMode ?? this.includeMode,
      matchTarget: matchTarget ?? this.matchTarget,
      enabled: enabled ?? this.enabled,
      notify: notify ?? this.notify,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'url': url,
    'name': name,
    'platform': platform.name,
    if (feedUrl != null) 'feedUrl': feedUrl,
    if (rssHubPath != null) 'rssHubPath': rssHubPath,
    if (feedUrlOverride != null) 'feedUrlOverride': feedUrlOverride,
    'includeKeywords': includeKeywords,
    'excludeKeywords': excludeKeywords,
    'includeMode': includeMode.name,
    'matchTarget': matchTarget.name,
    'enabled': enabled,
    'notify': notify,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Account.fromJson(Map<String, dynamic> j) {
    List<String> strings(Object? v) =>
        v is List ? v.map((e) => e.toString()).toList() : const [];
    return Account(
      id: j['id'] as String,
      url: j['url'] as String? ?? '',
      name: j['name'] as String? ?? '',
      platform: PlatformKind.fromName(j['platform'] as String?),
      feedUrl: j['feedUrl'] as String?,
      rssHubPath: j['rssHubPath'] as String?,
      feedUrlOverride: j['feedUrlOverride'] as String?,
      includeKeywords: strings(j['includeKeywords']),
      excludeKeywords: strings(j['excludeKeywords']),
      includeMode: j['includeMode'] == IncludeMode.all.name
          ? IncludeMode.all
          : IncludeMode.any,
      matchTarget: j['matchTarget'] == MatchTarget.titleOnly.name
          ? MatchTarget.titleOnly
          : MatchTarget.titleAndBody,
      enabled: j['enabled'] as bool? ?? true,
      notify: j['notify'] as bool? ?? true,
      createdAt:
          DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

/// フィードから読み取った 1 件分の投稿。
class FeedEntry {
  const FeedEntry({
    required this.id,
    required this.title,
    this.link,
    this.summary = '',
    this.published,
    this.imageUrl,
    this.author,
  });

  final String id;
  final String title;
  final String? link;
  final String summary;
  final DateTime? published;
  final String? imageUrl;
  final String? author;
}

class ParsedFeed {
  const ParsedFeed({this.title, this.siteLink, required this.entries});

  final String? title;
  final String? siteLink;
  final List<FeedEntry> entries;
}

/// タイムラインに保存される投稿。
class TimelineItem {
  TimelineItem({
    required this.key,
    required this.accountId,
    required this.title,
    this.link,
    this.summary = '',
    required this.publishedAt,
    required this.fetchedAt,
    this.imageUrl,
    this.read = false,
  });

  /// `accountId|entryId`
  final String key;
  final String accountId;
  final String title;
  final String? link;
  final String summary;
  final DateTime publishedAt;
  final DateTime fetchedAt;
  final String? imageUrl;
  bool read;

  Map<String, dynamic> toJson() => {
    'key': key,
    'accountId': accountId,
    'title': title,
    if (link != null) 'link': link,
    if (summary.isNotEmpty) 'summary': summary,
    'publishedAt': publishedAt.toIso8601String(),
    'fetchedAt': fetchedAt.toIso8601String(),
    if (imageUrl != null) 'imageUrl': imageUrl,
    'read': read,
  };

  factory TimelineItem.fromJson(Map<String, dynamic> j) => TimelineItem(
    key: j['key'] as String,
    accountId: j['accountId'] as String,
    title: j['title'] as String? ?? '',
    link: j['link'] as String?,
    summary: j['summary'] as String? ?? '',
    publishedAt:
        DateTime.tryParse(j['publishedAt'] as String? ?? '') ?? DateTime.now(),
    fetchedAt:
        DateTime.tryParse(j['fetchedAt'] as String? ?? '') ?? DateTime.now(),
    imageUrl: j['imageUrl'] as String?,
    read: j['read'] as bool? ?? false,
  );
}

/// アカウントごとの取得状況。
class AccountStatus {
  AccountStatus();

  DateTime? lastChecked;
  DateTime? lastSuccess;
  String? lastError;
  String? etag;
  String? lastModified;
  String? feedTitle;

  /// 最後に取得したフィード URL (変わったら初回扱いに戻す)
  String? feedUrl;

  /// 一度でも取得に成功したか (初回は既存の投稿を通知しない)
  bool initialized = false;

  /// 既に処理した投稿 ID (古い順)。
  final LinkedHashSet<String> seen = LinkedHashSet<String>();

  static const int maxSeen = 600;

  void markSeen(String id) {
    seen.remove(id);
    seen.add(id);
    while (seen.length > maxSeen) {
      seen.remove(seen.first);
    }
  }

  Map<String, dynamic> toJson() => {
    if (lastChecked != null) 'lastChecked': lastChecked!.toIso8601String(),
    if (lastSuccess != null) 'lastSuccess': lastSuccess!.toIso8601String(),
    if (lastError != null) 'lastError': lastError,
    if (etag != null) 'etag': etag,
    if (lastModified != null) 'lastModified': lastModified,
    if (feedTitle != null) 'feedTitle': feedTitle,
    if (feedUrl != null) 'feedUrl': feedUrl,
    'initialized': initialized,
    'seen': seen.toList(),
  };

  factory AccountStatus.fromJson(Map<String, dynamic> j) {
    final s = AccountStatus()
      ..lastChecked = DateTime.tryParse(j['lastChecked'] as String? ?? '')
      ..lastSuccess = DateTime.tryParse(j['lastSuccess'] as String? ?? '')
      ..lastError = j['lastError'] as String?
      ..etag = j['etag'] as String?
      ..lastModified = j['lastModified'] as String?
      ..feedTitle = j['feedTitle'] as String?
      ..feedUrl = j['feedUrl'] as String?
      ..initialized = j['initialized'] as bool? ?? false;
    final seen = j['seen'];
    if (seen is List) {
      for (final id in seen) {
        s.seen.add(id.toString());
      }
    }
    return s;
  }
}

/// アプリ全体の設定。
class AppSettings {
  const AppSettings({
    this.intervalMinutes = 15,
    this.rssHubBase = defaultRssHub,
    this.notificationsEnabled = true,
    this.maxItems = 500,
    this.closeToTray = true,
  });

  static const String defaultRssHub = 'https://rsshub.app';
  static const List<int> intervalChoices = [5, 10, 15, 30, 60, 180];

  final int intervalMinutes;
  final String rssHubBase;
  final bool notificationsEnabled;
  final int maxItems;

  /// デスクトップ: ウィンドウを閉じてもトレイに常駐する
  final bool closeToTray;

  AppSettings copyWith({
    int? intervalMinutes,
    String? rssHubBase,
    bool? notificationsEnabled,
    int? maxItems,
    bool? closeToTray,
  }) => AppSettings(
    intervalMinutes: intervalMinutes ?? this.intervalMinutes,
    rssHubBase: rssHubBase ?? this.rssHubBase,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    maxItems: maxItems ?? this.maxItems,
    closeToTray: closeToTray ?? this.closeToTray,
  );

  Map<String, dynamic> toJson() => {
    'intervalMinutes': intervalMinutes,
    'rssHubBase': rssHubBase,
    'notificationsEnabled': notificationsEnabled,
    'maxItems': maxItems,
    'closeToTray': closeToTray,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    intervalMinutes: j['intervalMinutes'] as int? ?? 15,
    rssHubBase: j['rssHubBase'] as String? ?? defaultRssHub,
    notificationsEnabled: j['notificationsEnabled'] as bool? ?? true,
    maxItems: j['maxItems'] as int? ?? 500,
    closeToTray: j['closeToTray'] as bool? ?? true,
  );
}

/// 取得結果やタイムラインなど、チェックのたびに更新される状態。
class FeedState {
  FeedState();

  final Map<String, AccountStatus> statuses = {};
  final List<TimelineItem> items = [];

  AccountStatus statusOf(String accountId) =>
      statuses.putIfAbsent(accountId, AccountStatus.new);

  int get unreadCount => items.where((i) => !i.read).length;

  /// 新しい順に並べ替え、上限を超えた古い投稿を削除する。
  void normalize(int maxItems) {
    final byKey = <String, TimelineItem>{};
    for (final i in items) {
      byKey[i.key] = i;
    }
    final sorted = byKey.values.toList()
      ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    items
      ..clear()
      ..addAll(sorted.take(maxItems));
  }

  void removeAccount(String accountId) {
    statuses.remove(accountId);
    items.removeWhere((i) => i.accountId == accountId);
  }

  Map<String, dynamic> toJson() => {
    'statuses': statuses.map((k, v) => MapEntry(k, v.toJson())),
    'items': items.map((i) => i.toJson()).toList(),
  };

  factory FeedState.fromJson(Map<String, dynamic> j) {
    final s = FeedState();
    final st = j['statuses'];
    if (st is Map) {
      st.forEach((k, v) {
        if (v is Map<String, dynamic>) {
          s.statuses[k.toString()] = AccountStatus.fromJson(v);
        }
      });
    }
    final items = j['items'];
    if (items is List) {
      for (final i in items) {
        if (i is Map<String, dynamic>) s.items.add(TimelineItem.fromJson(i));
      }
    }
    return s;
  }
}
