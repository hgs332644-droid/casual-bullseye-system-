import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/feed_checker.dart';
import '../core/text_utils.dart';

/// OS の通知を出す。Android / iOS / macOS / Windows / Linux 共通。
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _channelId = 'oshi_updates';
  static const _channelName = '推しの新着';

  Future<void> init() async {
    if (_ready) return;
    const darwin = DarwinInitializationSettings(
      // 許可のダイアログは requestPermission() で明示的に出す
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_notify'),
      iOS: darwin,
      macOS: darwin,
      linux: LinuxInitializationSettings(defaultActionName: '開く'),
      windows: WindowsInitializationSettings(
        appName: '推し通知',
        appUserModelId: 'com.oshinotifier.app',
        guid: '6f1d3b7e-2a4c-4e8f-9b51-3c7d2e9a1f40',
      ),
    );
    try {
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _onTap,
      );
      _ready = true;
    } catch (e) {
      debugPrint('通知の初期化に失敗: $e');
    }
  }

  /// 通知をタップして起動された場合、その投稿を開く。
  Future<void> handleLaunchNotification() async {
    // Windows / Linux はこの API に対応していない
    if (!_ready || !(Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
      return;
    }
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      final response = details?.notificationResponse;
      if (details?.didNotificationLaunchApp == true && response != null) {
        _onTap(response);
      }
    } catch (e) {
      debugPrint('起動時の通知を取得できませんでした: $e');
    }
  }

  static void _onTap(NotificationResponse response) {
    final link = response.payload;
    if (link == null || link.isEmpty) return;
    final uri = Uri.tryParse(link);
    if (uri != null) {
      launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// 通知の許可をリクエストする (Android 13+ / iOS / macOS)。
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    }
    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    if (Platform.isMacOS) {
      final mac = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      return await mac?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    return true;
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? link,
  }) async {
    if (!_ready) return;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: '登録したアカウントの新しい投稿・配信のお知らせ',
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(body),
      ),
      iOS: const DarwinNotificationDetails(threadIdentifier: _channelId),
      macOS: const DarwinNotificationDetails(threadIdentifier: _channelId),
      linux: const LinuxNotificationDetails(),
      windows: const WindowsNotificationDetails(),
    );
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: link,
      );
    } catch (e) {
      debugPrint('通知の表示に失敗: $e');
    }
  }

  /// 巡回結果の新着を通知する。
  Future<void> showNewPosts(List<NewPost> posts) async {
    for (final p in posts) {
      await show(
        id: stableHash(p.item.key) & 0x7FFFFFFF,
        title: '${p.account.name}（${p.account.platform.label}）',
        body: p.item.title,
        link: p.item.link,
      );
    }
  }
}
