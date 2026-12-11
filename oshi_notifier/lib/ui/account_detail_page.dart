import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/controller.dart';
import '../core/feed_checker.dart';
import '../core/feed_http.dart';
import '../core/models.dart';
import '../core/text_utils.dart';
import 'accounts_page.dart';
import 'widgets.dart';

/// アカウントごとの詳細設定 (キーワードフィルタなど)。
class AccountDetailPage extends StatefulWidget {
  const AccountDetailPage({super.key, required this.accountId});

  final String accountId;

  @override
  State<AccountDetailPage> createState() => _AccountDetailPageState();
}

class _AccountDetailPageState extends State<AccountDetailPage> {
  late final TextEditingController _name;
  late final TextEditingController _override;
  Timer? _nameDebounce;

  bool _previewBusy = false;
  List<PreviewEntry>? _preview;
  String? _previewError;

  @override
  void initState() {
    super.initState();
    final a = AppScope.read(context).accountById(widget.accountId);
    _name = TextEditingController(text: a?.name ?? '');
    _override = TextEditingController(text: a?.feedUrlOverride ?? '');
  }

  @override
  void dispose() {
    _nameDebounce?.cancel();
    _name.dispose();
    _override.dispose();
    super.dispose();
  }

  void _update(Account Function(Account a) change) {
    final c = AppScope.read(context);
    final a = c.accountById(widget.accountId);
    if (a == null) return;
    c.updateAccount(change(a));
    // フィルタが変わったらプレビューも作り直す
    if (_preview != null) unawaited(_runPreview());
  }

  void _onNameChanged(String v) {
    _nameDebounce?.cancel();
    _nameDebounce = Timer(const Duration(milliseconds: 500), () {
      if (v.trim().isNotEmpty) _update((a) => a.copyWith(name: v.trim()));
    });
  }

  Future<void> _runPreview() async {
    final c = AppScope.read(context);
    final a = c.accountById(widget.accountId);
    if (a == null) return;
    setState(() {
      _previewBusy = true;
      _previewError = null;
    });
    try {
      final (_, entries) = await FeedChecker(c.http).preview(a, c.settings);
      if (mounted) setState(() => _preview = entries);
    } on FetchException catch (e) {
      if (mounted) setState(() => _previewError = e.message);
    } on FormatException catch (e) {
      if (mounted) setState(() => _previewError = e.message);
    } finally {
      if (mounted) setState(() => _previewBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final a = c.accountById(widget.accountId);
    if (a == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('削除されました')));
    }
    final t = Theme.of(context);
    final status = c.statusOf(a.id);

    Widget section(String title, List<Widget> children, {String? help}) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: t.textTheme.titleMedium),
              if (help != null) ...[
                const SizedBox(height: 4),
                Text(
                  help,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('詳細設定'),
        actions: [
          IconButton(
            tooltip: 'ページを開く',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => openLink(context, a.url),
          ),
          IconButton(
            tooltip: '削除',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirmDeleteAccount(context, a)) {
                await c.removeAccount(a.id);
                if (context.mounted) Navigator.of(context).pop();
              }
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  PlatformAvatar(a.platform, size: 48),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.name, style: t.textTheme.titleLarge),
                        Text(
                          a.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              section('基本', [
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: '表示名'),
                  onChanged: _onNameChanged,
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('新着をチェックする'),
                  subtitle: const Text('オフにすると取得を一時停止します'),
                  value: a.enabled,
                  onChanged: (v) => _update((a) => a.copyWith(enabled: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('通知する'),
                  subtitle: const Text('オフにするとタイムラインに集めるだけになります'),
                  value: a.notify,
                  onChanged: (v) => _update((a) => a.copyWith(notify: v)),
                ),
              ]),
              section(
                'キーワードフィルタ',
                help:
                    '大文字・小文字、全角・半角は区別しません。'
                    '「/ライブ|配信/」のようにスラッシュで囲むと正規表現になります。'
                    '「、」区切りでまとめて追加できます。',
                [
                  Text('含むキーワード（この言葉があるときだけ通知）', style: t.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  KeywordEditor(
                    keywords: a.includeKeywords,
                    hint: '例: 配信、ライブ、告知',
                    onChanged: (v) => _update((a) => a.copyWith(includeKeywords: v)),
                  ),
                  if (a.includeKeywords.length > 1) ...[
                    const SizedBox(height: 12),
                    SegmentedButton<IncludeMode>(
                      segments: const [
                        ButtonSegment(value: IncludeMode.any, label: Text('どれかを含む')),
                        ButtonSegment(value: IncludeMode.all, label: Text('すべて含む')),
                      ],
                      selected: {a.includeMode},
                      onSelectionChanged: (s) =>
                          _update((a) => a.copyWith(includeMode: s.first)),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text('含まないキーワード（この言葉があれば通知しない）', style: t.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  KeywordEditor(
                    keywords: a.excludeKeywords,
                    exclude: true,
                    hint: '例: 切り抜き、PR、#ad',
                    onChanged: (v) => _update((a) => a.copyWith(excludeKeywords: v)),
                  ),
                  const SizedBox(height: 20),
                  Text('照合する範囲', style: t.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<MatchTarget>(
                    segments: const [
                      ButtonSegment(
                        value: MatchTarget.titleAndBody,
                        label: Text('タイトル＋本文'),
                      ),
                      ButtonSegment(value: MatchTarget.titleOnly, label: Text('タイトルのみ')),
                    ],
                    selected: {a.matchTarget},
                    onSelectionChanged: (s) =>
                        _update((a) => a.copyWith(matchTarget: s.first)),
                  ),
                ],
              ),
              section(
                'フィルタのプレビュー',
                help: '最新の投稿に今のフィルタを当てた結果を確認できます。',
                [
                  OutlinedButton.icon(
                    onPressed: _previewBusy ? null : _runPreview,
                    icon: _previewBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.filter_alt_outlined),
                    label: Text(_preview == null ? '最新の投稿で試す' : '再取得'),
                  ),
                  if (_previewError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _previewError!,
                        style: TextStyle(color: t.colorScheme.error),
                      ),
                    ),
                  if (_preview != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${_preview!.length} 件中 '
                      '${_preview!.where((p) => p.result.passed).length} 件が通知対象',
                      style: t.textTheme.labelMedium,
                    ),
                    for (final p in _preview!)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          p.result.passed ? Icons.notifications_active : Icons.block,
                          color: p.result.passed
                              ? t.colorScheme.primary
                              : t.colorScheme.outline,
                        ),
                        title: Text(
                          p.entry.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: p.result.passed
                              ? null
                              : TextStyle(color: t.colorScheme.outline),
                        ),
                        subtitle: Text(p.result.reason),
                        onTap: () => openLink(context, p.entry.link),
                      ),
                  ],
                ],
              ),
              section('取得元', [
                SelectableText(
                  a.effectiveFeedUrl(c.settings.rssHubBase) ?? '（未設定）',
                  style: t.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  status?.lastError != null
                      ? 'エラー: ${status!.lastError}'
                      : status?.lastChecked != null
                      ? '最終チェック: ${relativeTime(status!.lastChecked!)}'
                      : 'まだチェックしていません',
                  style: t.textTheme.bodySmall?.copyWith(
                    color: status?.lastError != null ? t.colorScheme.error : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _override,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: 'フィード URL を手動で指定（任意）',
                    hintText: 'https://example.com/feed.xml',
                    helperText: '自動で見つからない場合や、自分の RSSHub ルートを使う場合に',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.save_outlined),
                      tooltip: '保存',
                      onPressed: () {
                        final v = _override.text.trim();
                        _update(
                          (a) => v.isEmpty
                              ? a.copyWith(clearFeedUrlOverride: true)
                              : a.copyWith(feedUrlOverride: v),
                        );
                        FocusScope.of(context).unfocus();
                        showMessage(context, 'フィード URL を保存しました');
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                    onPressed: c.checking ? null : () => c.checkNow(accountId: a.id),
                    icon: const Icon(Icons.refresh),
                    label: Text(c.checking ? 'チェック中…' : 'このアカウントを今すぐチェック'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
