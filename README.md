# nee.

Macで話した言葉を、いま使っているアプリに入力します。録音と文字起こしはMacの中で行います。

**macOS 26以降・Apple Silicon** · [サイトで試す](https://nee.shigoto.dev) · [最新版をダウンロード（ZIP）](https://github.com/hayashiii-ghub/nee/releases/latest/download/nee-macos.zip) · [更新履歴](https://github.com/hayashiii-ghub/nee/releases)

## セットアップ

### 1. アプリを入れる

`nee-macos.zip` を開き、「nee.」（`nee.app`）を「アプリケーション」に移します。
Appleの公証は受けていません。[初回起動がブロックされたら](https://support.apple.com/102445)、配布元を確認したうえで、システム設定の「プライバシーとセキュリティ」から「このまま開く」を選びます。

### 2. 音声モデルを入れる

音声モデルはアプリに含まれていません。nee. に同梱のCrispASRがサーバーモードで扱えるGGUF形式の音声認識モデルを1つ用意してください。

**おすすめのモデル**

- [Cohere Transcribe 2](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q8_0.gguf)（標準版・約2.3GB）
- [Cohere Transcribe 2 Nano](https://huggingface.co/cstr/cohere-transcribe-2.0-nano-GGUF/resolve/9a191d6b52e9f34aeb69411cb801c0ec4931f857/cohere-transcribe-2-nano-q8_0.gguf)（軽量版・約0.5GB）

Finderで **⌘⇧G** を押し、`~/Library/Application Support/` を開きます。その中に `nee/models/` を作り、選んだ `.gguf` ファイルを1つだけ置きます。モデルを切り替えるときは、元のファイルを別の場所に移してから新しいファイルを置き、nee. を起動し直します。

Macを操作できるAIに任せる場合は、次の文を渡してください。

> https://github.com/hayashiii-ghub/nee のREADMEを読んで、nee. の音声モデルをセットアップして。`~/Library/Application Support/nee/models/` にモデルがあればそのまま使って。なければ、手持ちのモデル、標準版、軽量版のどれを使うか私に聞いて。推奨モデルをダウンロードする場合は、`script/fetch_engine.sh` の該当するSHA-256（標準版は `full`、軽量版は `nano`）と一致することを確認してから配置して。nee. を起動し直し、`http://127.0.0.1:8793/health` が `status: ok` を返すことを確認して。

<a name="3-話してみる"></a>

## 使い方

モデルを配置してから nee. を起動します。すでに起動していたら一度終了し、開き直します。初回は準備が必要な場合に設定の隣に「Status」が開きます。「Microphone」の「Allow…」を押し、macOSでマイクを許可します。「Not Now」で閉じた場合はメニューバーから「Status」を開いてください。

入力先にカーソルを置き、**Option + N** か画面下のピルを押して話します。

- 長押しすると、離したときに文字起こしが始まります。
- 短く押すと、もう一度押すまで録音します。
- 録音中は声に合わせて口が動き、文字起こし中は3つの点が出ます。

「Copies to clipboard」と出たら、**⌘V** で貼り付けられます。自動で貼り付けるには「Status」の「Auto-paste → Open Settings…」からアクセシビリティの「nee.」をオンにします。

## 設定と更新

メニューバーのピルをクリックすると、アイコンの下に設定が開きます。もう一度クリックするか、外側をクリックすると閉じます。下の項目をクリックするか ↑↓ で選ぶと、詳細が隣に開きます。右端では左に開きます。Esc で詳細を閉じ、もう一度押すと設定が閉じます。右上の × で直接閉じることもできます。

- 「Status」でマイク、貼り付け、音声エンジンの状態を確認できます。
- 「Shortcuts」でキーの表示をクリックし、新しい組み合わせを押します。Escか再クリックで入力を取り消せます。「Reset to ⌥N」で初期設定に戻せます。
- 「Pill color」で色を選びます。右端で作った色も保存されます。
- 「Show in menu bar」は初期状態でオンです。オフにしても、画面下のピルを右クリックして「Settings」を選べます。
- 「Open at login」でログイン時の起動を切り替えます。
- 「About nee.」でバージョンと自動更新の設定を確認します。ロゴ横の「Check for Updates…」で確認し、「Install」でダウンロード、「Relaunch」で再起動します。

設定の左下の「?」でこの手順を開き、右下の電源マークで nee. を終了します。どちらもメニューバーや画面下のピルを右クリックして選べます。

## ソースから実行する

Xcodeを用意し、リポジトリのルートで実行します。

```sh
make engine
make check
make run
```

`make engine` は音声エンジンを取得し、モデルがない場合だけ標準版をダウンロードします。軽量版を使う場合は初回に `NEE_MODEL=nano make engine` を実行します。手持ちのモデルを使う場合は先に上記のフォルダに置いてください。

`make run` は開発版を起動します。`make install` は既存の `/Applications/nee.app` を開発版に置き換えます。

## サイトを開発する

共通のDockerイメージ `dev-environment` を使い、リポジトリのルートで実行します。Node.js は [`site/.node-version`](site/.node-version)、Bun とビルドツールは [`site/package.json`](site/package.json) に固定しています。

```sh
docker compose run --rm dev bun install --frozen-lockfile
docker compose run --rm dev bun run check
docker compose run --rm dev bun run test
docker compose run --rm --service-ports dev bun run dev
```

[プレビュー](http://localhost:8797)を確認したら、Control + Cで終了します。同じサービスで `bun run cf:check` と `bun run cf:check:production` を実行すると、公開せずに検査できます。公開手順は [AGENTS.md](AGENTS.md#site) にあります。

## ライセンスとクレジット

音声認識エンジンには[CrispASR](https://github.com/CrispStrobe/CrispASR)を使っています。推奨モデルは[Cohere Transcribe 2](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)とCohere Transcribe 2 Nanoです。

[MIT](LICENSE) · [第三者ライセンス](THIRD_PARTY_NOTICES.md)
