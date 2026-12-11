import 'package:material_ui/material_ui.dart';

import '../app/controller.dart';
import '../core/models.dart';
import '../core/text_utils.dart';
import 'widgets.dart';

/// 集めた投稿を新しい順に並べる画面。
class TimelinePage extends StatefulWidget {
  const TimelinePage({super.key, required this.onOpenAccounts});

  final VoidCallback onOpenAccounts;

  @override
  State<TimelinePage> createState() => _TimelinePageState();
}

class _TimelinePageState extends State<TimelinePage> {
  String? _accountFilter;
  bool _unreadOnly = false;

  Future<void> _refresh(AppController c) async {
    final s = await c.checkNow();
    if (!mounted || s == null) return;
    showMessage(
      context,
      s.errors > 0
          ? '新着 ${s.newItems} 件（取得エラー ${s.errors} 件）'
          : (s.newItems > 0 ? '新着 ${s.newItems} 件' : '新着はありません'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    if (_accountFilter != null && c.accountById(_accountFilter!) == null) {
      _accountFilter = null;
    }
    final items = c.state.items.where((i) {
      if (_accountFilter != null && i.accountId != _accountFilter) return false;
      if (_unreadOnly && i.read) return false;
      return c.accountById(i.accountId) != null;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('タイムライン'),
        actions: [
          if (c.checking)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: '今すぐチェック',
              icon: const Icon(Icons.refresh),
              onPressed: c.accounts.isEmpty ? null : () => _refresh(c),
            ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'read') await c.markAllRead(accountId: _accountFilter);
              if (v == 'clear' && context.mounted) {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('タイムラインを空にしますか？'),
                    content: const Text('登録したアカウントや設定はそのまま残ります。'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('キャンセル'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('空にする'),
                      ),
                    ],
                  ),
                );
                if (ok == true) await c.clearTimeline();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'read', child: Text('すべて既読にする')),
              PopupMenuItem(value: 'clear', child: Text('タイムラインを空にする')),
            ],
          ),
        ],
      ),
      body: c.accounts.isEmpty
          ? EmptyState(
              icon: Icons.favorite_border,
              title: '推しを登録しましょう',
              message: 'アカウントの URL を追加すると、新しい投稿や配信をここに集めて通知します。',
              action: FilledButton.icon(
                onPressed: widget.onOpenAccounts,
                icon: const Icon(Icons.person_add),
                label: const Text('アカウントを追加'),
              ),
            )
          : Column(
              children: [
                _FilterBar(
                  selected: _accountFilter,
                  unreadOnly: _unreadOnly,
                  onSelect: (id) => setState(() => _accountFilter = id),
                  onUnreadOnly: (v) => setState(() => _unreadOnly = v),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => _refresh(c),
                    child: items.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 80),
                              EmptyState(
                                icon: Icons.inbox_outlined,
                                title: c.checking ? '取得しています…' : 'まだ投稿がありません',
                                message: _unreadOnly
                                    ? '未読の投稿はありません。'
                                    : 'フィルタ条件に合う新しい投稿が届くと、ここに表示されます。',
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                            itemCount: items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (context, i) => Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 760),
                                child: _ItemCard(item: items[i]),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selected,
    required this.unreadOnly,
    required this.onSelect,
    required this.onUnreadOnly,
  });

  final String? selected;
  final bool unreadOnly;
  final ValueChanged<String?> onSelect;
  final ValueChanged<bool> onUnreadOnly;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          FilterChip(
            label: const Text('未読のみ'),
            selected: unreadOnly,
            onSelected: onUnreadOnly,
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('すべて'),
            selected: selected == null,
            onSelected: (_) => onSelect(null),
          ),
          for (final a in c.accounts) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              avatar: PlatformAvatar(a.platform, size: 20),
              label: Text(a.name),
              selected: selected == a.id,
              onSelected: (_) => onSelect(selected == a.id ? null : a.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item});

  final TimelineItem item;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final account = c.accountById(item.accountId)!;
    final t = Theme.of(context);
    final unread = !item.read;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          c.markRead(item);
          openLink(context, item.link);
        },
        onLongPress: () => c.markRead(item),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PlatformAvatar(account.platform, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (unread)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: t.colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            account.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.labelLarge?.copyWith(
                              color: t.colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          relativeTime(item.publishedAt),
                          style: t.textTheme.labelSmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.titleSmall?.copyWith(
                        fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (item.summary.isNotEmpty && item.summary != item.title) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: t.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (item.imageUrl != null) ...[
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    item.imageUrl!,
                    width: 96,
                    height: 72,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
