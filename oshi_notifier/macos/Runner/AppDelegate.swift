import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // 「閉じてもトレイに常駐」ではウィンドウを隠すだけなので終了しない。
  // 常駐をオフにしてウィンドウを閉じた場合は終了する。
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  // Dock のアイコンをクリックしたら隠したウィンドウを再表示する
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      for window in sender.windows {
        window.makeKeyAndOrderFront(self)
      }
      sender.activate(ignoringOtherApps: true)
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
