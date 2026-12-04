# はなすボード

![はなすボード](docs/feature_graphic.png)

端末 1 台で、耳が聞こえない人とお世話をする人が、インターネットなしで会話するためのアプリ。無料。

## Android 版

- 画面 `web/index.html`、端末の機能 `android/src/net/gyogy6/deafcomm/MainActivity.java`。
- ビルド：Windows で `android/build.ps1`（Gradle なし。Android SDK コマンドラインツールと JDK 17 以上）。署名鍵は `-KeyStore` と `-KeyAlias`（または環境変数 `ANDROID_KEYSTORE` / `ANDROID_KEY_ALIAS`）、パスワードは環境変数 `ANDROID_KEY_PASS`。出力 `android/build/HanasuBoard-<版>.apk`。
- Android 8.0 以上ならどの機種でも入る。ネットなしの音声認識は Android 12 以上で端末に仕組みがある機種だけ。無い機種でも文字・定型文・手書きで会話できる。
- 権限はマイクだけ。インターネット権限なし（アプリ自身は通信できない）。記録は端末内だけ、バックアップ・機種変更転送から除外。
- 画面だけならブラウザで `web/index.html` を開いて試せる（音声はブラウザの機能で代用）。

## iPad 版（Swift）

### iPad に入れる（無料・Mac 不要）

1. iPad に Apple 純正の「Swift Playgrounds」（無料）を App Store から入れる。
2. `DeafCommApp.swiftpm` フォルダを iPad に移す（AirDrop、ファイル App、USB など）。
3. Swift Playgrounds で開き、▶（実行）を押す。マイクと音声認識の許可を聞かれたら「許可」。
4. アプリの設定画面「音声データの状態」を見る。足りないものだけ、インターネットがある場所で 1 回入れる（設定アプリの検索欄で「音声入力」「声」と検索。メニューの場所は iPadOS の版で変わるため）。
5. あとは機内モードでも使える。次からは Swift Playgrounds の「マイ App」から開く。

音声データが入っていない iPad でも、文字（入力欄・定型文・手書き）だけで会話できる。

### 費用

| 方法 | 費用 | 期限 |
|---|---|---|
| Swift Playgrounds で動かす（推奨） | 0 円 | なし |
| Mac の Xcode + 無料 Apple ID で入れる | 0 円 | 約 7 日ごとに入れ直し |
| App Store / TestFlight | 有料の開発者登録が必要 | — |

### セキュリティ

- 通信するコードなし。外部ライブラリ・広告・解析なし。Apple 純正の部品だけ。
- 音声認識は iPad の中だけで行う（サーバーに送る方式は使わない）。録音は保存しない。
- 会話・手書き・定型文は iPad の中だけ。iCloud 同期なし、iCloud / パソコンへのバックアップからも外す。
- ロック中は保存ファイルを読めない（iOS のデータ保護）。
- アプリ切り替え画面の縮小表示に会話を写さない。
- 他社製キーボードを使わせない（入力文字が外部アプリに渡らないように）。
- 会話を残す期間を設定できる（期限なし / 1日 / 7日 / 30日）。
- 権限はマイクと音声認識だけ。

### 入っている機能

| 機能 | 場所 |
|---|---|
| 声 → 文字（端末内認識のみ） | `Services/SpeechRecognizer.swift` |
| 文字 → 声 | `Services/SpeechSynthesizer.swift` |
| 定型文（初期 33 文・編集可） | `Views/PhraseListView.swift`, `Data/PhraseStore.swift` |
| 入力（本人 / 介助者）・はい／いいえ・手書き | `Views/ConversationView.swift`, `Views/DrawingView.swift` |
| 向かいの人に表示を向ける | `Views/ConversationView.swift` |
| 履歴・保存場所・保存期間 | `Models/Models.swift`, `Data/SecureStore.swift` |
| 緊急ボタン（119番通報ではない） | `Services/AlarmPlayer.swift` |
| 文字サイズ・設定 | `Views/Style.swift`, `Views/SettingsView.swift` |
