import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/keyword_filter.dart';
import '../core/platform_kind.dart';

/// サービスの色とロゴ文字の丸アイコン。
class PlatformAvatar extends StatelessWidget {
  const PlatformAvatar(this.platform, {super.key, this.size = 40});

  final PlatformKind platform;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Color(platform.colorValue);
    final onColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    final label = platform.shortLabel;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        label,
        style: TextStyle(
          color: onColor,
          fontWeight: FontWeight.w800,
          fontSize: size * (label.length >= 3 ? 0.28 : 0.38),
          height: 1,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: t.colorScheme.primary),
              const SizedBox(height: 16),
              Text(title, style: t.textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                message,
                style: t.textTheme.bodyMedium?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// キーワードをチップで追加・削除する入力欄。
class KeywordEditor extends StatefulWidget {
  const KeywordEditor({
    super.key,
    required this.keywords,
    required this.onChanged,
    required this.hint,
    this.exclude = false,
  });

  final List<String> keywords;
  final ValueChanged<List<String>> onChanged;
  final String hint;
  final bool exclude;

  @override
  State<KeywordEditor> createState() => _KeywordEditorState();
}

class _KeywordEditorState extends State<KeywordEditor> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _add() {
    // 「、」「,」や改行で区切って複数まとめて追加できる
    final parts = _text.text
        .split(RegExp(r'[,、\n]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return;
    for (final p in parts) {
      final err = KeywordFilter.validate(p);
      if (err != null) {
        setState(() => _error = err);
        return;
      }
    }
    final next = [...widget.keywords];
    for (final p in parts) {
      if (!next.contains(p)) next.add(p);
    }
    widget.onChanged(next);
    _text.clear();
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  errorText: _error,
                  isDense: true,
                ),
                onSubmitted: (_) => _add(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: _add,
              icon: const Icon(Icons.add),
              tooltip: '追加',
            ),
          ],
        ),
        if (widget.keywords.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in widget.keywords)
                InputChip(
                  label: Text(k),
                  avatar: Icon(
                    widget.exclude ? Icons.block : Icons.check_circle_outline,
                    size: 18,
                    color: widget.exclude ? scheme.error : scheme.primary,
                  ),
                  onDeleted: () => widget.onChanged(
                    widget.keywords.where((e) => e != k).toList(),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

Future<void> openLink(BuildContext context, String? link) async {
  final uri = link == null ? null : Uri.tryParse(link);
  if (uri == null) return;
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('リンクを開けませんでした')),
    );
  }
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
