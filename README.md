# nee.

Macで話した言葉を、いま使っているアプリに入力します。録音と文字起こしはMacの中で行います。

**macOS 26以降・Apple Silicon** · [サイトで試す](https://nee.shigoto.dev) · [最新版をダウンロード](https://github.com/hayashiii-ghub/nee/releases/latest/download/nee-macos.zip) · [更新履歴](https://github.com/hayashiii-ghub/nee/releases)

## セットアップ

### 1. アプリを入れる

`nee-macos.zip` を開き、「nee.」（`nee.app`）を「アプリケーション」に移します。
Appleの公証は受けていません。[初回起動がブロックされたら](https://support.apple.com/102445)、配布元を確認したうえで、システム設定の「プライバシーとセキュリティ」から「このまま開く」を選びます。

### 2. 音声モデルを入れる

[音声モデル（約2.3GB）](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q8_0.gguf)を別途ダウンロードします。
Finderで **⌘⇧G** を押し、`~/Library/Application Support/` を開きます。その中に `nee/models/` を作り、`cohere-transcribe-2-q8_0.gguf` を置きます。モデルは1つだけ置いてください。

Macを操作できるAIに任せる場合は、次の文を渡してください。

> https://github.com/hayashiii-ghub/nee のREADMEを読んで、nee. の音声モデルをセットアップして。保存先は `~/Library/Application Support/nee/models/`。モデルがない場合だけダウンロードし、`script/fetch_engine.sh` の full 用SHA-256と一致することを確認してから配置して。nee. を起動し直し、`http://127.0.0.1:8793/health` が `status: ok` を返すことを確認して。

<a name="3-話してみる"></a>

## 使い方

nee. を起動し、マイクを許可します。すでに起動していたら一度終了し、開き直します。

入力先にカーソルを置き、**Option + N** か画面下のピルを押して話します。

- 長押しすると、離したときに文字起こしが始まります。
- 短く押すと、もう一度押すまで録音します。
- 録音中は声に合わせて口が動き、文字起こし中は3つの点が出ます。

「Copies to clipboard」と出たら、**⌘V** で貼り付けられます。自動で貼り付けるには「Open Settings…」からアクセシビリティの「nee.」をオンにします。

## 設定と更新

メニューバーのピルをクリックすると設定が開きます。先頭の行を押すと、マイク、貼り付け、音声エンジンの状態がわかります。

- 「Dictation shortcut」のキーを押してショートカットを変更します。Escでキャンセルし、「Reset to ⌥N」で初期値に戻せます。
- 「Pill color」で色を選びます。右端で作った色も保存されます。
- 「Show in menu bar」は初期状態でオンです。オフにしても、画面下のピルを右クリックして「Settings」を選べます。
- 「Open at login」でログイン時の起動を切り替えます。
- 「Updates」でバージョンと自動更新の設定を確認します。「Check for Updates…」で手動でも確認できます。

設定の一番下にある「Help」でこの手順を開き、「Quit nee.」で終了します。どちらもメニューバーや画面下のピルを右クリックして選べます。

## ソースから実行する

Xcodeを用意し、リポジトリのルートで実行します。

```sh
make engine
make check
make run
```

`make engine` は音声エンジンを取得し、モデルがない場合だけダウンロードします。`make run` は開発版を起動します。`make install` は既存の `/Applications/nee.app` を開発版に置き換えます。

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

音声認識には[Cohere Transcribe 2](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)と[CrispASR](https://github.com/CrispStrobe/CrispASR)を使っています。

[MIT](LICENSE) · [第三者ライセンス](THIRD_PARTY_NOTICES.md)
