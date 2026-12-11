import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../core/feed_checker.dart';
import '../core/feed_http.dart';
import 'notification_service.dart';
import 'store.dart';

/// iOS の Info.plist (BGTaskSchedulerPermittedIdentifiers) と
/// AppDelegate.swift に書いた ID と一致させること。
const String kBackgroundTaskId = 'com.oshinotifier.app.check';

bool get isMobile => Platform.isAndroid || Platform.isIOS;
bool get isDesktop => Platform.isMacOS || Platform.isWindows || Platform.isLinux;

/// バックグラウンドで呼ばれるエントリポイント (Android / iOS)。
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await runBackgroundCheck();
      return true;
    } catch (e) {
      debugPrint('バックグラウンド巡回に失敗: $e');
      return false;
    }
  });
}

/// アプリが閉じている間の巡回。保存済みの状態を読んで、更新して保存する。
Future<void> runBackgroundCheck() async {
  final store = await Store.open();
  final accounts = await store.loadAccounts();
  if (accounts.isEmpty) return;
  final settings = await store.loadSettings();
  final state = await store.loadState();
  await NotificationService.instance.init();

  final http = FeedHttp();
  try {
    final summary = await FeedChecker(http).checkAll(
      accounts: accounts,
      settings: settings,
      state: state,
    );
    await store.saveState(state);
    await NotificationService.instance.showNewPosts(summary.toNotify);
  } finally {
    http.close();
  }
}

class BackgroundScheduler {
  const BackgroundScheduler._();

  static bool _initialized = false;

  /// 定期巡回を (再) 登録する。モバイル OS の制約で最短 15 分。
  static Future<void> schedule(int intervalMinutes) async {
    if (!isMobile) return;
    try {
      if (!_initialized) {
        await Workmanager().initialize(backgroundDispatcher);
        _initialized = true;
      }
      await Workmanager().registerPeriodicTask(
        kBackgroundTaskId,
        kBackgroundTaskId,
        frequency: Duration(minutes: max(15, intervalMinutes)),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );
    } catch (e) {
      debugPrint('バックグラウンド巡回の登録に失敗: $e');
    }
  }
}
