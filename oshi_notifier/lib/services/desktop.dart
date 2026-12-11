import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart' as wm;

import '../app/controller.dart';
import 'background.dart';

/// デスクトップ (macOS / Windows / Linux) でトレイに常駐させる。
///
/// ウィンドウを閉じてもアプリは終了せず、バックグラウンドで巡回を続ける。
class DesktopIntegration {
  DesktopIntegration._();

  static tray.TrayIcon? _icon;
  static wm.Window? _window;

  static Future<void> init(AppController controller) async {
    if (!isDesktop) return;
    try {
      _window = wm.WindowManager.instance.getCurrent();
      _setUpTray(controller);
      _window?.addListener((event) {
        if (event is wm.WindowCloseRequestedEvent &&
            controller.settings.closeToTray &&
            _icon != null) {
          event.request.cancel();
          _window?.hide();
        }
      });
    } catch (e) {
      // トレイが使えない環境では普通のウィンドウとして動かす
      debugPrint('トレイの初期化に失敗: $e');
    }
  }

  static void _setUpTray(AppController controller) {
    if (!tray.TrayManager.instance.isSupported()) return;
    final icon = tray.TrayIcon.create();
    if (icon == null) return;

    final image = tray.ImageAsset.fromAsset(
      Platform.isWindows ? 'assets/tray/tray_icon.ico' : 'assets/tray/tray_icon.png',
    );
    if (image != null) icon.icon = image;
    icon.setTooltip('推し通知');

    final menu = tray.Menu.create();
    if (menu != null) {
      void add(String label, VoidCallback onClick) {
        final item = tray.MenuItem.createWithLabelAndType(
          label,
          tray.MenuItemType.normal,
        );
        if (item == null) return;
        item.addListener((e) {
          if (e is tray.MenuItemClickedEvent) onClick();
        });
        menu.addItem(item);
      }

      add('推し通知を開く', showWindow);
      add('今すぐチェック', () => controller.checkNow());
      menu.addSeparator();
      add('終了', quit);
      icon.setContextMenu(menu);
      icon.setContextMenuTrigger(tray.ContextMenuTrigger.rightClicked);
    }

    icon.addListener((e) {
      if (e is tray.TrayIconClickedEvent || e is tray.TrayIconDoubleClickedEvent) {
        showWindow();
      }
    });
    icon.setVisible(true);
    _icon = icon;
  }

  static void showWindow() {
    final w = _window;
    if (w == null) return;
    if (w.isMinimized) w.restore();
    w.show();
    w.focus();
  }

  static void quit() {
    _icon?.setVisible(false);
    exit(0);
  }
}
