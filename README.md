# nee.

話した言葉を入力したり、選んだ文章を読み上げたりできます。音声はMacの中で処理します。

**[nee. をダウンロード](https://github.com/hayashiii-ghub/nee/releases/latest/download/nee-macos.dmg)** · [デモ](https://nee.shigoto.dev/) · [更新履歴](https://github.com/hayashiii-ghub/nee/releases)

macOS 26以降 · Apple Silicon

<a href="https://nee.shigoto.dev/?lang=ja">
  <picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="./.github/readme/compact-dark.png">
    <source media="(max-width: 600px)" srcset="./.github/readme/compact-light.png">
    <source media="(prefers-color-scheme: dark)" srcset="./.github/readme/wide-dark.png">
    <img src="./.github/readme/wide-light.png" width="640" alt="nee. のデモを見る。Macで読み上げ中の画面に表示される赤いバー">
  </picture>
</a>

## セットアップ

- **DMGの場合**　DMGを開き、「nee.」を「Applications」にドラッグします。アプリケーションフォルダから「nee.」を開きます。
- **ZIPの場合**　ZIPを展開し、`nee.app` を開いて「Install & Open」を選びます。

- **話して入力したい** → 初回は「Nano」を選んで「Download」を押し、マイクを許可します。
- **読み上げだけ使いたい** → 「Read aloud only」を選び、アクセシビリティを許可します。

読み上げ用の声は3種類とも同梱しています。読み上げだけならマイクも追加のダウンロードも不要です。

Appleの公証は受けていません。開けないときは配布元を確認し、[Appleの案内](https://support.apple.com/ja-jp/102445)に従ってください。

<a name="3-話してみる"></a>

## 使い方

**音声入力**　入力したい場所にカーソルを置き、**Option + N** を押しながら話して、離します。短く押した場合は、もう一度押すと録音が止まります。

文字起こしの結果でクリップボードが置き換わります。自動貼り付けには「Dictation → Accessibility」で許可が必要です。入力先が変わったときなどは **⌘V** で貼り付けてください。

<a name="read-aloud"></a>

**読み上げ**　文章を選び、**Option + Shift + N** で開始します。もう一度押すと止まります。「Pill & voice」で声、速さ、音量を選べます。選択した文章の読み上げにはアクセシビリティの許可が必要です。

<details>
<summary>音声入力のモデルを選ぶ・保存先を確認する</summary>

「Dictation → Speech model」で切り替えます。初期設定はNanoです。前のモデルは残るので、いつでも戻せます。

- [Cohere Transcribe 2 Nano](https://huggingface.co/cstr/cohere-transcribe-2.0-nano-GGUF/resolve/9a191d6b52e9f34aeb69411cb801c0ec4931f857/cohere-transcribe-2-nano-q8_0.gguf)（Nano・約0.5GB、速さ重視）
- [Cohere Transcribe 2](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q8_0.gguf)（Standard・約2.3GB、精度重視）

モデルの保存先はMacの `~/Library/Application Support/nee/models/` です。Finderで **⌘⇧G** を押してこのパスを入力します。手持ちのモデルはCrispASRのサーバーモードに対応する `.gguf` を置き、nee. を起動し直してください。

途中で終了した場合は「Resume」で再開できます。「On demand」または「Ready」になれば入力できます。

</details>

<details>
<summary>名前や専門用語を辞書に登録する</summary>

「Dictionary → Add Word…」で、例えば表記に「音羽」、読みに「おとわ」を入力します。「Both」で保存すると、音声入力では「おとわ」が「音羽」に変わり、読み上げでは「音羽」を「おとわ」と読みます。

</details>

<details>
<summary>AIに声で報告してもらう</summary>

「Integrations → Connect」でCodex、Claude Code、Grok Build、Antigravityに [nee-speak](skills/nee-speak/SKILL.md) を追加できます。nee. を起動したまま、接続したAIで新しい会話を開いてください。

- 「この会話では報告もneeで」で完了報告と質問を聞けます。
- 「今の説明をneeで読んで」で一度だけ読み上げます。
- 「もう声はいらない」で以後の読み上げを止めます。

指定はその会話だけに適用されます。音声入力中や読み上げ中の報告は省略します。

</details>

<details>
<summary>ターミナルから読み上げる</summary>

起動中のnee. に文章を渡します。マイクやアクセシビリティの許可は不要です。

```sh
/Applications/nee.app/Contents/MacOS/nee speak "確認が終わりました。"
printf '%s' "次に進みますか？" | /Applications/nee.app/Contents/MacOS/nee speak --if-idle -
```

`speak` は前の読み上げを置き換えます。`--if-idle` を付けると待機中だけ読み上げます。標準出力は受付時に `reading`、見送り時に `skipped` です。`pause`、`resume`、`stop`、`status` も使えます。

</details>

<details>
<summary>設定と更新</summary>

メニューバーのアイコンをクリックするか、画面下のピルを右クリックして「Settings」を選びます。「Shortcuts」でキー、「General」でログイン時の起動を変更できます。更新は「Version」で確認します。

</details>

<details>
<summary>開発者向けの手順</summary>

### ソースから実行する

Xcodeを用意し、リポジトリのルートで実行します。

```sh
make engine
make check
make run
```

`make engine` は音声エンジンを取得します。モデルがない場合はNanoも取得します。Standardを選ぶには初回に `NEE_MODEL=full make engine` を使います。`make install` は既存の `/Applications/nee.app` を開発版に置き換えます。

### サイトを開発する

共通のDockerイメージ `dev-environment` を使います。

```sh
docker compose run --rm dev bun install --frozen-lockfile
docker compose run --rm dev bun run check
docker compose run --rm dev bun run test
docker compose run --rm --service-ports dev bun run dev
```

[プレビュー](http://localhost:8797)は Control + C で終了します。[公開手順](AGENTS.md#site)

</details>

<details>
<summary>ライセンスとクレジット</summary>

nee. 本体は [MIT](LICENSE) です。音声認識には [CrispASR](https://github.com/CrispStrobe/CrispASR) を使います。[Cohere Transcribe 2 Nano](https://huggingface.co/CohereLabs/cohere-transcribe-2.0-nano) と [Standard](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) は選んだモデルのGGUF版を別途取得します。

読み上げには [chibi-tts](https://github.com/simulacra-inc/chibi-tts)、[chibi-yomi](https://github.com/simulacra-inc/chibi-yomi)、[chibi-runtime](https://github.com/simulacra-inc/chibi-runtime) を同梱しています。chibi-tts に追加学習で nee の声を加え、4ビットに量子化しました。

上記のCohereモデルとchibiの各コンポーネントには [Apache License 2.0](Assets/Chibi/LICENSE) が適用されます。[第三者ライセンス](THIRD_PARTY_NOTICES.md)

</details>
