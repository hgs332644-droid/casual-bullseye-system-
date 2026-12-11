# 推し通知（Oshi Notifier）

いろいろなサービスに散らばった**推しの更新をまとめて集めて、通知するアプリ**です。
アカウントの URL をリストに追加するだけで準備完了。アカウントごとに
「このキーワードを含むときだけ通知」「このキーワードを含むなら通知しない」を設定できます。

対応 OS: **macOS / Windows / Android / iOS**（おまけで Linux）

## できること

- **URL を貼るだけで登録**：YouTube・X・Bluesky・note などは URL からサービスを自動判定。
  普通のブログやサイトは、ページ内の RSS / Atom を自動で探します
- **タイムライン**：全アカウントの新着を新しい順に表示。未読バッジ、アカウント別・未読のみの絞り込み
- **OS の通知**：新着が届くと通知。タップで投稿を開きます
- **アカウントごとの詳細設定**
  - 含むキーワード（「どれかを含む」／「すべて含む」）
  - 含まないキーワード（こちらが優先）
  - 照合範囲（タイトル＋本文／タイトルのみ）
  - 通知オン・オフ（オフにするとタイムラインに集めるだけ）、取得の一時停止
  - **フィルタのプレビュー**：最新の投稿に今の設定を当てて「通知される／されない」と理由を表示
  - フィード URL の手動指定
- **バックグラウンドでチェック**
  - Android / iOS：アプリを閉じていても OS のバックグラウンド処理で定期チェック
  - macOS / Windows：ウィンドウを閉じてもトレイ（メニューバー）に常駐してチェック
- **他の端末へ移行**：設定を JSON で書き出し → 別の端末で読み込み

### キーワードの書き方

| 書き方 | 意味 |
| --- | --- |
| `配信` | 「配信」を含む |
| `ライブ、告知、歌枠` | 「、」区切りでまとめて追加 |
| `/第\d+回/` | スラッシュで囲むと正規表現 |

大文字・小文字、全角・半角（`ＬＩＶＥ` = `live`、`ﾗｲﾌﾞ` = `ライブ`）は区別しません。

## 対応サービス

| サービス | 取得方法 | 登録する URL の例 |
| --- | --- | --- |
| YouTube | 公式 RSS | `https://www.youtube.com/@handle`、`/channel/UC…` |
| Bluesky | 公式 RSS | `https://bsky.app/profile/xxx.bsky.social` |
| Mastodon / Misskey | 公式 RSS | `https://mastodon.social/@user` または `@user@misskey.io` |
| note | 公式 RSS | `https://note.com/user` |
| アメブロ | 公式 RSS | `https://ameblo.jp/blog-id` |
| ニコニコ動画 | 公式 RSS | `https://www.nicovideo.jp/user/12345` |
| Reddit / GitHub / Tumblr / Medium | 公式フィード | |
| ブログ・Web サイト全般 | ページから自動検出 | はてなブログ、WordPress など |
| X (Twitter) | RSSHub | `https://x.com/user` |
| Instagram | RSSHub | `https://www.instagram.com/user/` |
| TikTok | RSSHub | `https://www.tiktok.com/@user` |
| Twitch（配信開始） | RSSHub | `https://www.twitch.tv/user` |
| Threads | RSSHub | `https://www.threads.net/@user` |
| pixiv / pixivFANBOX / Fantia | RSSHub | `https://www.pixiv.net/users/123` など |
| bilibili / Weibo | RSSHub | |

### RSSHub について（重要）

X・Instagram・TikTok などは公式のフィードが無いため、オープンソースの
[RSSHub](https://docs.rsshub.app) を通して取得します。

- 初期設定は公開インスタンス `https://rsshub.app` ですが、混雑や制限のため**失敗することが多い**です
- **X や Instagram は RSSHub 側にログイン情報（Cookie など）の設定が必要**で、公開インスタンスではほぼ使えません。
  安定して使うには自分で RSSHub を立てて（Docker で簡単に起動できます）、
  アプリの「設定 → RSSHub の URL」にその URL を入れてください
- 取得に失敗しているアカウントは、アカウント一覧に赤字でエラー内容が表示されます

## インストール

GitHub Actions が push のたびに全 OS 向けのアプリをビルドします。
リポジトリの **Actions → 「推し通知 build」→ 最新の実行 → Artifacts** からダウンロードしてください。
（`v1.0.0` のようなタグを push すると Releases ページにも添付されます）

| OS | ファイル | インストール方法 |
| --- | --- | --- |
| Android | `oshi-notifier-android.apk` | 端末にコピーして開く（「提供元不明のアプリ」を許可）。初回起動時に通知を許可 |
| Windows | `oshi-notifier-windows.zip` | 展開して `oshi_notifier.exe` を実行。SmartScreen が出たら「詳細情報 → 実行」 |
| macOS | `oshi-notifier-macos.zip` | 展開して `OshiNotifier.app` を「アプリケーション」へ。署名なしのため初回は右クリック →「開く」 |
| iOS | `oshi-notifier-ios-unsigned.ipa` | 署名なしのため、AltStore / Sideloadly などで自分の Apple ID で署名してインストール |
| Linux | `oshi-notifier-linux.tar.gz` | 展開して `bundle/oshi_notifier` を実行 |

> App Store / Google Play で配布するには、それぞれの開発者アカウントでの署名と審査が必要です。

## 自分でビルドする

[Flutter](https://docs.flutter.dev/get-started/install) 3.50 以降が必要です。

```bash
cd oshi_notifier
flutter pub get
flutter test             # ユニットテスト
flutter run              # 接続中の端末 / デスクトップで起動

flutter build apk        # Android
flutter build ios        # iOS（macOS + Xcode が必要）
flutter build macos      # macOS（macOS が必要）
flutter build windows    # Windows（Windows + Visual Studio が必要）
```

アイコンを変えたいときは `assets/icon/app_icon.png` を差し替えて `dart run flutter_launcher_icons`。

## 制限事項

- **リアルタイムではありません**。各サービスのフィードを定期的に見に行く方式（ポーリング）です
  - デスクトップ：設定した間隔（5 分〜）でチェック
  - Android：アプリを閉じている間は最短 15 分間隔（省電力設定によってはさらに遅れます）
  - iOS：バックグラウンドのタイミングは iOS が決めるため、数十分〜数時間空くことがあります。
    確実に受け取りたい場合はアプリを開いて引っ張って更新してください
- 初めて登録したアカウントの既存の投稿は通知しません（タイムラインに既読として入ります）
- 3 日以上前の投稿や、1 回のチェックで 4 件目以降の新着は通知しません（タイムラインには入ります）
- X / Instagram などはサービス側の仕様変更で RSSHub が動かなくなることがあります

## ソースコードの構成

```
lib/
├── main.dart                     起動処理
├── core/                         Flutter に依存しないロジック（テスト対象）
│   ├── source_resolver.dart      URL → サービス判定・フィード URL 変換・自動検出
│   ├── feed_parser.dart          RSS 2.0 / RSS 1.0 / Atom / JSON Feed の解析
│   ├── keyword_filter.dart       含む / 含まないキーワード判定（全角半角・正規表現）
│   ├── feed_checker.dart         巡回・新着判定・通知対象の決定
│   ├── feed_http.dart            HTTP 取得（ETag / If-Modified-Since 対応）
│   └── models.dart               アカウント・設定・タイムラインのデータ
├── services/
│   ├── store.dart                JSON ファイルへの保存
│   ├── notification_service.dart OS の通知
│   ├── background.dart           Android / iOS のバックグラウンド巡回
│   └── desktop.dart              macOS / Windows / Linux のトレイ常駐
├── app/controller.dart           画面と保存・巡回をつなぐ状態管理
└── ui/                           画面（タイムライン・アカウント・詳細設定・設定）
```
