import Flutter
import UIKit
import UserNotifications
import flutter_local_notifications
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // アプリ起動中も通知バナーを表示する
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate

    // バックグラウンド巡回 (BGAppRefreshTask)。ID は Info.plist と Dart 側
    // (lib/services/background.dart の kBackgroundTaskId) と同じにする。
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "com.oshinotifier.app.check",
      earliestBeginInSeconds: NSNumber(value: 15 * 60)
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    // バックグラウンドの isolate からもプラグインを使えるようにする
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
