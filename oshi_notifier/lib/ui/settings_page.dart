import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/controller.dart';
import '../core/models.dart';
import '../services/background.dart';
import '../services/notification_service.dart';
import 'widgets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _rssHub;

  @override
  void initState() {
    super.initState();
    _rssHub = TextEditingController(
      text: AppScope.read(context).settings.rssHubBase,
    );
  }

  @override
  void dispose() {
    _rssHub.dispose();
    super.dispose();
  }

  String _intervalLabel(int m) => m >= 60 ? '${m ~/ 60} 時間ごと' : '$m 分ごと';

  Future<void> _saveRssHub(AppController c) async {
    var v = _rssHub.text.trim().replaceAll(RegExp(r'/+$'), '');
    if (v.isEmpty) v = AppSettings.defaultRssHub;
    if (!v.startsWith('http://') && !v.startsWith('https://')) v = 'https://$v';
    _rssHub.text = v;
    await c.updateSettings(c.settings.copyWith(rssHubBase: v));
    if (mounted) showMessage(context, 'RSSHub の URL を保存しました');
  }

  Future<void> _export(AppController c) async {
    await Clipboard.setData(ClipboardData(text: c.exportJson()));
    if (mounted) {
      showMessage(context, '設定をクリップボードにコピーしました。他の端末で「読み込み」してください');
    }
  }

  Future<void> _import(AppController c) async {
    final text = TextEditingController();
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    text.text = data?.text ?? '';
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('設定の読み込み'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: text,
            maxLines: 10,
            decoration: const InputDecoration(
              hintText: '書き出した JSON を貼り付けてください',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('読み込む'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final added = await c.importJson(text.text);
      _rssHub.text = c.settings.rssHubBase;
      if (mounted) showMessage(context, '$added 件のアカウントを追加しました');
    } on FormatException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final t = Theme.of(context);

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        text,
        style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.primary),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              header('通知'),
              SwitchListTile(
                title: const Text('通知を受け取る'),
                subtitle: const Text('オフでもタイムラインには集めます'),
                value: s.notificationsEnabled,
                onChanged: (v) =>
                    c.updateSettings(s.copyWith(notificationsEnabled: v)),
              ),
              ListTile(
                title: const Text('通知のテスト'),
                subtitle: const Text('通知が届くか確認します'),
                trailing: const Icon(Icons.notifications_outlined),
                onTap: () async {
                  await NotificationService.instance.requestPermission();
                  await NotificationService.instance.show(
                    id: 1,
                    title: '推し通知',
                    body: '通知のテストです。推しの新着はこのように届きます。',
                  );
                },
              ),
              header('チェック'),
              ListTile(
                title: const Text('チェック間隔'),
                subtitle: Text(
                  isMobile
                      ? 'アプリを閉じている間は OS の制限により 15 分以上の間隔になり、'
                            'タイミングは OS が調整します'
                      : 'アプリを起動している間、この間隔でチェックします',
                ),
                trailing: DropdownButton<int>(
                  value: AppSettings.intervalChoices.contains(s.intervalMinutes)
                      ? s.intervalMinutes
                      : 15,
                  items: [
                    for (final m in AppSettings.intervalChoices)
                      DropdownMenuItem(value: m, child: Text(_intervalLabel(m))),
                  ],
                  onChanged: (v) {
                    if (v != null) c.updateSettings(s.copyWith(intervalMinutes: v));
                  },
                ),
              ),
              ListTile(
                title: const Text('タイムラインの保存件数'),
                trailing: DropdownButton<int>(
                  value: const [200, 500, 1000, 2000].contains(s.maxItems) ? s.maxItems : 500,
                  items: [
                    for (final n in const [200, 500, 1000, 2000])
                      DropdownMenuItem(value: n, child: Text('$n 件')),
                  ],
                  onChanged: (v) {
                    if (v != null) c.updateSettings(s.copyWith(maxItems: v));
                  },
                ),
              ),
              if (isDesktop)
                SwitchListTile(
                  title: const Text('閉じてもトレイに常駐する'),
                  subtitle: const Text('ウィンドウを閉じてもバックグラウンドでチェックを続けます'),
                  value: s.closeToTray,
                  onChanged: (v) => c.updateSettings(s.copyWith(closeToTray: v)),
                ),
              header('RSSHub'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'X・Instagram・TikTok・Twitch などの公式フィードが無いサービスは '
                  'RSSHub を通して取得します。公開インスタンスは混雑や制限で失敗しやすいため、'
                  '安定して使うには自分で立てた RSSHub の URL を指定してください。',
                  style: t.textTheme.bodySmall,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  controller: _rssHub,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: 'RSSHub の URL',
                    hintText: AppSettings.defaultRssHub,
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.save_outlined),
                      tooltip: '保存',
                      onPressed: () => _saveRssHub(c),
                    ),
                  ),
                  onSubmitted: (_) => _saveRssHub(c),
                ),
              ),
              header('データ'),
              ListTile(
                leading: const Icon(Icons.upload_outlined),
                title: const Text('設定を書き出す'),
                subtitle: const Text('アカウントと詳細設定をクリップボードにコピー（他の端末へ移行）'),
                onTap: () => _export(c),
              ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('設定を読み込む'),
                subtitle: const Text('書き出した JSON を貼り付けてアカウントを追加'),
                onTap: () => _import(c),
              ),
              header('このアプリについて'),
              const ListTile(
                title: Text('推し通知'),
                subtitle: Text(
                  'いろいろなサービスの推しの更新を集めて通知します。\n'
                  'macOS / Windows / Android / iOS 対応',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
