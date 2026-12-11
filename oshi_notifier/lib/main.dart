import 'package:material_ui/material_ui.dart';

import 'app/controller.dart';
import 'services/background.dart';
import 'services/desktop.dart';
import 'services/notification_service.dart';
import 'services/store.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final controller = AppController(await Store.open());
  await controller.load();

  await NotificationService.instance.init();
  if (isMobile || isDesktop) {
    await NotificationService.instance.requestPermission();
  }
  await DesktopIntegration.init(controller);

  runApp(OshiApp(controller: controller));

  controller.start();
  await NotificationService.instance.handleLaunchNotification();
}
