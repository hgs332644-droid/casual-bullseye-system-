import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/controller.dart';
import '../core/feed_http.dart';
import '../core/feed_parser.dart';
import '../core/models.dart';
import '../core/platform_kind.dart';
import '../core/source_resolver.dart';
import '../core/text_utils.dart';
import 'widgets.dart';

Future<Account?> showAddAccountSheet(BuildContext context) {
  return showModalBottomSheet<Account>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => AppScope(
      controller: AppScope.read(context),
      child: const _AddAccountSheet(),
    ),
  );
}

class _AddAccountSheet extends StatefulWidget {
  const _AddAccountSheet();

  @override
  State<_AddAccountSheet> createState() => _AddAccountSheetState();
}

class _AddAccountSheetState extends State<_AddAccountSheet> {
  final _url = TextEditingController();
  final _name = TextEditingController();

  bool _busy = false;
  String? _error;
  ResolvedSource? _source;
  ParsedFeed? _feed;
  String? _feedError;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text != null && text.isNotEmpty) {
      _url.text = text;
      await _resolve();
    }
  }

  Future<void> _resolve() async {
    final c = AppScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
      _source = null;
      _feed = null;
      _feedError = null;
    });
    try {
      final source = await SourceResolver.resolve(_url.text, c.http);
      if (c.hasAccountUrl(source.url)) {
        throw const ResolveException('このアカウントは既に登録されています');
      }
      ParsedFeed? feed;
      String? feedError;
      final feedUrl = source.feedUrl ??
          '${c.settings.rssHubBase.replaceAll(RegExp(r'/+$'), '')}${source.rssHubPath}';
      try {
        final res = await c.http.get(feedUrl);
        feed = FeedParser.parse(res.body, baseUrl: feedUrl);
      } on FetchException catch (e) {
        feedError = e.message;
      } on FormatException catch (e) {
        feedError = e.message;
      }
      if (!mounted) return;
      setState(() {
        _source = source;
        _feed = feed;
        _feedError = feedError;
        _name.text = _cleanTitle(feed?.title) ?? source.suggestedName;
      });
    } on ResolveException catch (e) {
      setState(() => _error = e.message);
    } on FetchException catch (e) {
      setState(() => _error = 'ページを取得できませんでした: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _cleanTitle(String? t) {
    if (t == null) return null;
    final s = t.trim();
    if (s.isEmpty || s.length > 60) return null;
    return s;
  }

  Future<void> _add() async {
    final source = _source;
    if (source == null) return;
    final c = AppScope.read(context);
    final account = await c.addAccount(source, name: _name.text);
    if (mounted) Navigator.of(context).pop(account);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final source = _source;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('推しのアカウントを追加', style: t.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'プロフィールやチャンネルの URL を貼り付けてください。',
              style: t.textTheme.bodyMedium?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              decoration: InputDecoration(
                labelText: 'アカウント URL',
                hintText: 'https://www.youtube.com/@example',
                errorText: _error,
                errorMaxLines: 3,
                suffixIcon: IconButton(
                  tooltip: '貼り付け',
                  icon: const Icon(Icons.content_paste),
                  onPressed: _busy ? null : _paste,
                ),
              ),
              onSubmitted: (_) => _resolve(),
            ),
            const SizedBox(height: 12),
            if (source == null)
              FilledButton.icon(
                onPressed: _busy ? null : _resolve,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: Text(_busy ? '確認しています…' : '確認'),
              ),
            if (source != null) ...[
              _ResultCard(source: source, feed: _feed, feedError: _feedError),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: '表示名'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  TextButton(
                    onPressed: () => setState(() => _source = null),
                    child: const Text('やり直す'),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _add,
                    icon: const Icon(Icons.add),
                    label: const Text('追加'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            const _SupportedServices(),
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.source, this.feed, this.feedError});

  final ResolvedSource source;
  final ParsedFeed? feed;
  final String? feedError;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final entries = feed?.entries.take(3).toList() ?? const <FeedEntry>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PlatformAvatar(source.platform),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(source.platform.label, style: t.textTheme.titleMedium),
                      Text(
                        source.platform.viaRssHub
                            ? 'RSSHub 経由で取得します'
                            : '公式フィードから取得します',
                        style: t.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (feed != null)
                  Icon(Icons.check_circle, color: t.colorScheme.primary),
              ],
            ),
            const SizedBox(height: 12),
            if (feedError != null)
              Text(
                '⚠ フィードを確認できませんでした: $feedError\n'
                '${source.platform.viaRssHub ? '公開 RSSHub ではこのサービスが制限されていることがあります。'
                          '設定で自分の RSSHub を指定するか、詳細設定でフィード URL を指定してください。' : 'このまま追加して、後で再確認することもできます。'}',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.error),
              )
            else if (entries.isEmpty)
              Text('まだ投稿がありません', style: t.textTheme.bodySmall)
            else ...[
              Text('最新の投稿', style: t.textTheme.labelMedium),
              const SizedBox(height: 4),
              for (final e in entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '・${e.title}'
                    '${e.published != null ? '（${relativeTime(e.published!)}）' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.bodySmall,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SupportedServices extends StatelessWidget {
  const _SupportedServices();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final direct = PlatformKind.values.where((p) => !p.viaRssHub).toList();
    final hub = PlatformKind.values.where((p) => p.viaRssHub).toList();
    Widget chips(List<PlatformKind> list) => Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final p in list)
          Chip(
            avatar: PlatformAvatar(p, size: 20),
            label: Text(p.label),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text('対応サービス', style: t.textTheme.titleSmall),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('公式フィード（安定）', style: t.textTheme.labelMedium),
        const SizedBox(height: 6),
        chips(direct),
        const SizedBox(height: 12),
        Text('RSSHub 経由', style: t.textTheme.labelMedium),
        const SizedBox(height: 6),
        chips(hub),
        const SizedBox(height: 8),
        Text(
          'その他のブログやサイトは、ページ内の RSS / Atom を自動で探します。\n'
          'Mastodon / Misskey は「@user@server」形式でも追加できます。',
          style: t.textTheme.bodySmall,
        ),
      ],
    );
  }
}
