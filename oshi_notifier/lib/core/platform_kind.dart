/// 対応しているサービスの種類。
///
/// [viaRssHub] が true のサービスは公式のフィードが無いため、
/// RSSHub (https://docs.rsshub.app) 経由で取得する。
enum PlatformKind {
  youtube('YouTube', 'YT', 0xFFFF0033),
  x('X (Twitter)', 'X', 0xFF111111, viaRssHub: true),
  instagram('Instagram', 'IG', 0xFFE1306C, viaRssHub: true),
  tiktok('TikTok', 'TT', 0xFF25F4EE, viaRssHub: true),
  twitch('Twitch', 'Tw', 0xFF9146FF, viaRssHub: true),
  threads('Threads', '@', 0xFF333333, viaRssHub: true),
  bluesky('Bluesky', 'Bs', 0xFF1185FE),
  fediverse('Mastodon / Misskey', 'M', 0xFF6364FF),
  note('note', 'n', 0xFF41C9B4),
  ameblo('アメブロ', 'Ab', 0xFF2D8C3C),
  niconico('ニコニコ', 'ニ', 0xFF252525),
  pixiv('pixiv', 'P', 0xFF0096FA, viaRssHub: true),
  fanbox('pixivFANBOX', 'FB', 0xFFF7B500, viaRssHub: true),
  fantia('Fantia', 'Fa', 0xFFEA4C89, viaRssHub: true),
  bilibili('bilibili', 'bi', 0xFF00A1D6, viaRssHub: true),
  weibo('Weibo', 'Wb', 0xFFE6162D, viaRssHub: true),
  reddit('Reddit', 'R', 0xFFFF4500),
  github('GitHub', 'GH', 0xFF24292F),
  blog('ブログ / Webサイト', 'B', 0xFF8D6E63),
  rss('RSS / Atom', 'RSS', 0xFFF26522);

  const PlatformKind(
    this.label,
    this.shortLabel,
    this.colorValue, {
    this.viaRssHub = false,
  });

  final String label;
  final String shortLabel;
  final int colorValue;
  final bool viaRssHub;

  static PlatformKind fromName(String? name) {
    for (final k in PlatformKind.values) {
      if (k.name == name) return k;
    }
    return PlatformKind.rss;
  }
}
