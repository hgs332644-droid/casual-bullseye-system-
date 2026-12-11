import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../core/feed_checker.dart';
import '../core/feed_http.dart';
import '../core/models.dart';
import '../core/source_resolver.dart';
import '../services/background.dart';
import '../services/notification_service.dart';
import '../services/store.dart';

/// アプリ全体の状態を持ち、画面と保存・巡回をつなぐ。
class AppController extends ChangeNotifier with WidgetsBindingObserver {
  AppController(this.store, {FeedHttp? http}) : http = http ?? FeedHttp();

  final Store store;
  final FeedHttp http;

  List<Account> accounts = [];
  AppSettings settings = const AppSettings();
  FeedState state = FeedState();

  bool checking = false;
  DateTime? lastRun;
  Timer? _timer;

  Future<void> load() async {
    accounts = await store.loadAccounts();
    settings = await store.loadSettings();
    state = await store.loadState();
    notifyListeners();
  }

  /// 定期巡回を開始する。
  void start() {
    WidgetsBinding.instance.addObserver(this);
    _restartTimer();
    unawaited(BackgroundScheduler.schedule(settings.intervalMinutes));
    unawaited(checkNow());
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(
      Duration(minutes: settings.intervalMinutes),
      (_) => checkNow(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !isMobile || checking) return;
    // バックグラウンド巡回の結果を読み直してから、必要なら巡回する
    unawaited(() async {
      this.state = await store.loadState();
      notifyListeners();
      final last = lastRun;
      if (last == null || DateTime.now().difference(last).inMinutes >= 3) {
        await checkNow();
      }
    }());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    http.close();
    super.dispose();
  }

  // ------------------------------------------------------------ 巡回

  /// 今すぐ巡回する。[accountId] を指定するとそのアカウントだけ。
  Future<CheckSummary?> checkNow({String? accountId}) async {
    if (checking) return null;
    final targets = accountId == null
        ? accounts
        : accounts.where((a) => a.id == accountId).toList();
    if (targets.isEmpty) return null;

    checking = true;
    notifyListeners();
    try {
      final summary = await FeedChecker(http).checkAll(
        accounts: targets,
        settings: settings,
        state: state,
      );
      // 巡回中に削除されたアカウントの投稿を取り除く
      final ids = accounts.map((a) => a.id).toSet();
      state.items.removeWhere((i) => !ids.contains(i.accountId));
      state.statuses.removeWhere((k, _) => !ids.contains(k));
      await store.saveState(state);
      await NotificationService.instance.showNewPosts(summary.toNotify);
      lastRun = DateTime.now();
      return summary;
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  // -------------------------------------------------------- アカウント

  Account? accountById(String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  AccountStatus? statusOf(String id) => state.statuses[id];

  bool hasAccountUrl(String url) =>
      accounts.any((a) => a.url == url || a.feedUrl == url);

  static String _newId() {
    final r = Random();
    return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
        '${r.nextInt(1 << 30).toRadixString(36)}';
  }

  Future<Account> addAccount(ResolvedSource source, {required String name}) async {
    final account = Account(
      id: _newId(),
      url: source.url,
      name: name.trim().isEmpty ? source.suggestedName : name.trim(),
      platform: source.platform,
      feedUrl: source.feedUrl,
      rssHubPath: source.rssHubPath,
      createdAt: DateTime.now(),
    );
    accounts = [...accounts, account];
    notifyListeners();
    await store.saveAccounts(accounts);
    unawaited(_checkWhenIdle(account.id));
    return account;
  }

  /// 巡回中なら終わるのを待ってから、そのアカウントだけ取得する。
  Future<void> _checkWhenIdle(String accountId) async {
    for (var i = 0; i < 60 && checking; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    await checkNow(accountId: accountId);
  }

  Future<void> updateAccount(Account updated) async {
    final before = accountById(updated.id);
    accounts = [
      for (final a in accounts) a.id == updated.id ? updated : a,
    ];
    notifyListeners();
    await store.saveAccounts(accounts);
    if (before != null &&
        before.effectiveFeedUrl(settings.rssHubBase) !=
            updated.effectiveFeedUrl(settings.rssHubBase)) {
      unawaited(_checkWhenIdle(updated.id));
    }
  }

  Future<void> removeAccount(String id) async {
    accounts = accounts.where((a) => a.id != id).toList();
    state.removeAccount(id);
    notifyListeners();
    await store.saveAccounts(accounts);
    await store.saveState(state);
  }

  /// [newIndex] は [oldIndex] の項目を取り除いた後の位置。
  Future<void> reorderAccounts(int oldIndex, int newIndex) async {
    final list = [...accounts];
    list.insert(newIndex, list.removeAt(oldIndex));
    accounts = list;
    notifyListeners();
    await store.saveAccounts(accounts);
  }

  // ------------------------------------------------------ タイムライン

  Future<void> markRead(TimelineItem item) async {
    if (item.read) return;
    item.read = true;
    notifyListeners();
    await store.saveState(state);
  }

  Future<void> markAllRead({String? accountId}) async {
    for (final i in state.items) {
      if (accountId == null || i.accountId == accountId) i.read = true;
    }
    notifyListeners();
    await store.saveState(state);
  }

  Future<void> clearTimeline() async {
    state.items.clear();
    notifyListeners();
    await store.saveState(state);
  }

  // ------------------------------------------------------------- 設定

  Future<void> updateSettings(AppSettings next) async {
    final intervalChanged = next.intervalMinutes != settings.intervalMinutes;
    settings = next;
    notifyListeners();
    await store.saveSettings(settings);
    if (intervalChanged) {
      _restartTimer();
      await BackgroundScheduler.schedule(settings.intervalMinutes);
    }
  }

  /// 他の端末へ移すための書き出し (アカウントと詳細設定)。
  String exportJson() => const JsonEncoder.withIndent('  ').convert({
    'app': 'oshi_notifier',
    'version': 1,
    'settings': settings.toJson(),
    'accounts': accounts.map((a) => a.toJson()).toList(),
  });

  /// 書き出したデータを読み込む。追加したアカウント数を返す。
  Future<int> importJson(String text) async {
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      throw const FormatException('JSON の形式が正しくありません');
    }
    if (j is! Map || j['accounts'] is! List) {
      throw const FormatException('推し通知の書き出しデータではありません');
    }
    var added = 0;
    final list = [...accounts];
    for (final raw in j['accounts'] as List) {
      if (raw is! Map<String, dynamic>) continue;
      final a = Account.fromJson({...raw, 'id': _newId()});
      if (list.any((e) => e.url == a.url)) continue;
      list.add(a);
      added++;
    }
    accounts = list;
    final s = j['settings'];
    if (s is Map<String, dynamic>) {
      await updateSettings(AppSettings.fromJson(s));
    }
    notifyListeners();
    await store.saveAccounts(accounts);
    if (added > 0) unawaited(checkNow());
    return added;
  }
}

/// ウィジェットツリーから [AppController] を取り出す。
class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// 再描画の購読をせずに取り出す (ボタンの処理など)。
  static AppController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
