import 'package:material_ui/material_ui.dart';

import '../app/controller.dart';
import '../core/models.dart';
import '../core/text_utils.dart';
import 'account_detail_page.dart';
import 'add_account_sheet.dart';
import 'widgets.dart';

/// 登録した推しアカウントの一覧。
class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});

  Future<void> _add(BuildContext context) async {
    final added = await showAddAccountSheet(context);
    if (added != null && context.mounted) {
      showMessage(context, '「${added.name}」を追加しました');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('アカウント（${c.accounts.length}）')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add_link),
        label: const Text('URL を追加'),
      ),
      body: c.accounts.isEmpty
          ? EmptyState(
              icon: Icons.person_add_alt,
              title: 'アカウントが登録されていません',
              message:
                  'YouTube・X・Instagram・TikTok・Twitch・Bluesky・note・アメブロ・ブログなど、'
                  '推しのアカウント URL を貼り付けるだけで準備完了です。',
              action: FilledButton.icon(
                onPressed: () => _add(context),
                icon: const Icon(Icons.add_link),
                label: const Text('URL を追加'),
              ),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 96, top: 4),
              itemCount: c.accounts.length,
              onReorderItem: c.reorderAccounts,
              buildDefaultDragHandles: false,
              itemBuilder: (context, i) {
                final a = c.accounts[i];
                return _AccountTile(key: ValueKey(a.id), account: a, index: i);
              },
            ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({super.key, required this.account, required this.index});

  final Account account;
  final int index;

  String _filterSummary() {
    final parts = <String>[];
    if (account.includeKeywords.isNotEmpty) {
      final joiner = account.includeMode == IncludeMode.all ? ' かつ ' : ' / ';
      parts.add('含む: ${account.includeKeywords.join(joiner)}');
    }
    if (account.excludeKeywords.isNotEmpty) {
      parts.add('除外: ${account.excludeKeywords.join(' / ')}');
    }
    return parts.join('　');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final status = c.statusOf(account.id);
    final unread = c.state.items
        .where((i) => i.accountId == account.id && !i.read)
        .length;

    final String statusText;
    Color? statusColor;
    if (!account.enabled) {
      statusText = '停止中';
    } else if (status?.lastError != null) {
      statusText = 'エラー: ${status!.lastError}';
      statusColor = t.colorScheme.error;
    } else if (status?.lastChecked != null) {
      statusText = '最終チェック ${relativeTime(status!.lastChecked!)}';
    } else {
      statusText = 'チェック待ち';
    }
    final filter = _filterSummary();

    return Dismissible(
      key: ValueKey('dismiss-${account.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        color: t.colorScheme.errorContainer,
        child: Icon(Icons.delete, color: t.colorScheme.onErrorContainer),
      ),
      confirmDismiss: (_) => confirmDeleteAccount(context, account),
      onDismissed: (_) => c.removeAccount(account.id),
      child: ListTile(
        leading: Badge(
          isLabelVisible: unread > 0,
          label: Text('$unread'),
          child: Opacity(
            opacity: account.enabled ? 1 : 0.4,
            child: PlatformAvatar(account.platform),
          ),
        ),
        title: Text(account.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              account.platform.viaRssHub
                  ? '${account.platform.label}（RSSHub 経由）'
                  : account.platform.label,
              maxLines: 1,
            ),
            if (filter.isNotEmpty)
              Text(
                filter,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.colorScheme.primary),
              ),
            Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodySmall?.copyWith(color: statusColor),
            ),
          ],
        ),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: account.notify ? '通知オン' : '通知オフ（集めるだけ）',
              icon: Icon(
                account.notify
                    ? Icons.notifications_active
                    : Icons.notifications_off_outlined,
              ),
              color: account.notify ? t.colorScheme.primary : null,
              onPressed: () =>
                  c.updateAccount(account.copyWith(notify: !account.notify)),
            ),
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle),
              ),
            ),
          ],
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AccountDetailPage(accountId: account.id),
          ),
        ),
      ),
    );
  }
}

Future<bool> confirmDeleteAccount(BuildContext context, Account account) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('アカウントを削除しますか？'),
      content: Text('「${account.name}」と、集めた投稿を削除します。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('削除'),
        ),
      ],
    ),
  );
  return ok ?? false;
}
