# nee.

話した言葉をいつものアプリに入力したり、選んだ文章を日本語の3つの声で読み上げたりできます。録音・文字起こし・読み上げはMacの中で行います。

**macOS 26以降・Apple Silicon** · [サイトで試す](https://nee.shigoto.dev) · [最新版をダウンロード（ZIP）](https://github.com/hayashiii-ghub/nee/releases/latest/download/nee-macos.zip) · [更新履歴](https://github.com/hayashiii-ghub/nee/releases)

## セットアップ

### 1. アプリを入れる

ダウンロードした `nee-macos.zip` を「ダウンロード」で展開し、中の `nee.app` を開きます。「Install & Open」で「アプリケーション」にコピーし、そこから起動します。Finderで先にアプリを「アプリケーション」に移してから開くこともできます。すでにあるアプリは上書きしません。
Appleの公証は受けていません。[初回起動がブロックされたら](https://support.apple.com/102445)、配布元を確認したうえで、システム設定の「プライバシーとセキュリティ」から「このまま開く」を選びます。

読み上げ用の3つの声はアプリに入っています。初回に「Read aloud only」を選ぶと、音声認識モデルやマイクの設定を省いて選択文の読み上げに必要なアクセシビリティの案内へ進めます。[文章を読み上げる](#read-aloud)に進んでください。

### 2. 音声入力用のモデルを入れる

初回案内でモデルを選び、「Download」を押します。初期設定はNanoです。すでにモデルがあればそのまま使います。後で設定する場合は「Not Now」で閉じ、メニューバーから「Dictation」を開き直せます。

- [Cohere Transcribe 2 Nano](https://huggingface.co/cstr/cohere-transcribe-2.0-nano-GGUF/resolve/9a191d6b52e9f34aeb69411cb801c0ec4931f857/cohere-transcribe-2-nano-q8_0.gguf)（Nano・約0.5GB、速さ重視）
- [Cohere Transcribe 2](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q8_0.gguf)（Standard・約2.3GB、精度重視）

切り替えるときは「Dictation」→「Speech model」でモデル名を押します。未取得のモデルは「Download & Use」で追加します。前のモデルは残るので、再ダウンロードせずに戻せます。切り替え後は次の起動時も選んだモデルを使います。

ダウンロード中も進捗を見ながら権限設定に進めます。初回案内の「Try dictation」で録音した内容はその場に表示し、ほかのアプリには貼り付けません。設定を閉じても続き、完了後はファイルを検証して自動で読み込みます。アプリの更新時もダウンロードし直す必要はありません。

通信が切れると復旧後に自動で続きを取得します。途中で nee. を終了した場合は、次回「Dictation」で「Resume」を押すと再開します。「Cancel」を押すと、そのダウンロードの途中データを破棄します。音声入力のモデルを選び直す場合も「Cancel」を押してください。

<details>
<summary>手持ちのモデルを使う</summary>

同梱のCrispASRがサーバーモードで扱えるGGUF形式のモデルを使えます。Finderで **⌘⇧G** を押し、`~/Library/Application Support/` を開きます。その中に `nee/models/` を作り、手持ちの `.gguf` ファイルを置いて、nee. を起動し直します。複数あるときは「Dictation」→「Speech model」で選べます。

Macを操作できるAIに任せる場合は、次の文を渡してください。

> https://github.com/hayashiii-ghub/nee のREADMEを読んで、nee. の音声モデルをセットアップして。`~/Library/Application Support/nee/models/` にモデルがあればそのまま使って。なければ、手持ちのモデル、標準版、軽量版のどれを使うか私に聞いて。推奨モデルをダウンロードする場合は、`script/fetch_engine.sh` の該当するSHA-256（標準版は `full`、軽量版は `nano`）と一致することを確認してから配置して。nee. を起動し直し、「Dictation」の「Speech model」が「On demand」か「Ready」になっていることを確認して。

</details>

<a name="3-話してみる"></a>

## 使い方

「Dictation」で「Microphone」の「Allow…」を押し、macOSでマイクを許可します。「Speech model」が「On demand」か「Ready」になったら音声入力を使えます。

起動時は「On demand」で待機し、録音を始めると音声認識モデルを読み込みます。文字起こしの終了後やモデルの切り替え後、音声入力を10分間使わないとメモリを解放します。モデルはMacに残り、次回の録音時に自動で読み込みます。

入力先にカーソルを置き、**Option + N** か画面下のピルを押して話します。

- 長押しすると、離したときに文字起こしが始まります。
- 短く押すと、もう一度押すまで録音します。
- 録音中は声に合わせて口が動き、文字起こし中は3つの点が出ます。

音声入力すると、直前にコピーした内容は文字起こしに置き換わります。自動で貼り付けた後も、**⌘V** でもう一度貼り付けられます。入力先に文字が表示されるまでは、別のものをコピーしないでください。

録音開始時と入力先が変わった場合や、同じ入力先だと確認できない場合は、コピーだけを行います。コピーだけの場合はメニューバーにも3秒間「⌘V」が出ます。「Copied. Press ⌘V to paste」と出たら、入力先を確認して **⌘V** で貼り付けます。自動で貼り付けるには「Dictation」の「Accessibility → Open Settings…」からアクセシビリティの「nee.」をオンにします。

## 音声入力と読み上げの辞書

「Dictionary」で「Add Word…」を押すと、辞書を開いたまま設定一覧が編集画面に切り替わります。表記（Word）と読み（Reading）を入力し、使い道を選んで「Save」（⌘S）で保存します。「Cancel」（Esc）で変更を取り消せます。

たとえば「音羽」と「おとわ」を登録すると、次のように使えます。

- **Both**（初期値）では、音声入力で「おとわ」を「音羽」に直し、読み上げで「音羽」を「おとわ」と読みます。
- **Dictation** は音声入力だけ、**Read aloud** は読み上げだけに使います。

音声入力では、文字起こしの結果から登録した読みを探します。ひらがなとカタカナは同じ読みとして扱い、「音は」など別の表記はそのまま残します。同じ読みを音声入力に使えるのは1語だけです。

登録した単語はこのMacに保存され、「My words」に並びます。単語をクリックすると編集や削除ができます。設定一覧の件数は自分で登録した単語だけを数えます。

<a name="read-aloud"></a>

## 文章を読み上げる

「Pill & voice」で **nee**（標準）・**nene**・**neo** の名前を押すと声が切り替わります。右の ▶ で、選択を変えずに試聴できます。

- 「Speed」で読み上げの速度を0.7〜1.5倍に調整できます。初期値は1.0倍です。
- 「Volume」で読み上げの音量を0〜150%に調整できます。初期値は100%です。短い返事や語尾も聞き取りやすいように声の大きさを自動で揃え、音割れを防ぐために大きな音を抑えます。Mac本体の音量は変わりません。

1. 「Pill & voice」に「Open Settings…」が出ていたら、アクセシビリティで「nee.」を許可します。
2. 他のアプリで文章を選び、**⌥⇧N** を押します。アプリが選択内容を提供できない場合はピルの上にメッセージが出ます。クリップボードの内容は変わりません。
3. 一時停止中はメニューバーのピルに一時停止マークが出ます。途中で止めて後から続きを聞くには、ピルを右クリックして「Pause Reading」→「Resume Reading」を使います。「Pill & voice」の「Pause」「Resume」でも操作できます。
4. もう一度 **⌥⇧N** を押すか「Stop」を選ぶと終了します。**⌥N** またはピルを押すと読み上げを終了して音声入力に切り替わります。

読み上げ中にMacの音声出力先が変わると、読み上げは停止します。新しい出力先で自動再開することはありません。

日本語向けの声で、英文も同じ声で読みます。日付の `2026-12-21` は「2026年12月21日」、`#123` は「123番」、⌥⇧N は「オプション、シフト、エヌ」と読みます。Markdownのリンクは表示名、直接書かれたURLは「リンク」と読みます。文中の短いコマンドは読み、バッククォート3つやチルダ3つで囲んだコードブロックは飛ばします。

声の名前の読み方は「Dictionary」の「Voice names」で変更できます。標準では読み上げだけに使い、用途を変更したときは名前の横に表示します。「Reset」→「Save」で標準の読みと用途に戻せます。

### AIに声で報告してもらう

「Integrations」で使いたいAIの「Connect」を押します。Codex、Claude Code、Grok Build、Antigravity に対応しています。選んだAIに `nee-speak` スキルを追加します。nee. は起動したまま、各AIで新しい会話を開いて頼んでください。

| 頼み方 | 読み上げる内容 |
| --- | --- |
| この会話では報告もneeで | 完了報告の要点と、返事が必要な質問 |
| neeで質問だけ | 作業を進めるために必要な質問 |
| 今の説明をneeで読んで | 指定した内容を一度だけ |
| もう声はいらない | 以後の読み上げを終了 |

「質問だけ」と伝えると、音声での報告を頼んでいる間は質問だけに切り替わります。音声を頼んでいないときは、そのまま無音です。

読み上げの指定はその会話だけに適用します。AIがこのMacでコマンドを実行できる必要があります。録音、文字起こし、読み上げ、一時停止の間は音声を省き、あとから再生しません。返答はテキストにも残ります。

「Update」でスキルを更新できます。「Connected」（更新がある場合は「…」）から「Disconnect…」を選ぶと、確認後に解除します。自分で編集したスキルは上書きしません。

### ターミナルから読み上げる

nee. を起動して、同梱の実行ファイルに文章を渡します。マイクとアクセシビリティの許可は不要です。

```sh
/Applications/nee.app/Contents/MacOS/nee speak "確認が終わりました。"
printf '%s' "次の作業に進みますか？" | /Applications/nee.app/Contents/MacOS/nee speak -
printf '%s' "確認が終わりました。" | /Applications/nee.app/Contents/MacOS/nee speak --if-idle -
/Applications/nee.app/Contents/MacOS/nee pause
/Applications/nee.app/Contents/MacOS/nee resume
/Applications/nee.app/Contents/MacOS/nee status
/Applications/nee.app/Contents/MacOS/nee stop
```

`speak` は受け付けた時点で戻り、次の文章は前の読み上げを置き換えます。音声入力中・文字起こし中は受け付けません。`--if-idle` を付けると待機中だけ受け付けます。受付と見送りはどちらも終了コードが0なので、標準出力の `reading`（受付）と `skipped`（見送り）で判別します。

`--help` と `-h` はヘルプを表示します。この文字列自体を読み上げたい場合や履歴に残したくない文章は、標準入力から渡してください。上限はUTF-8で1 MiBです。

## 設定と更新

メニューバーのピルをクリックすると、アイコンの下に設定が開きます。もう一度クリックするか、外側をクリックすると閉じます。下の項目をクリックするか ↑↓ で選ぶと、詳細が隣に開きます。右端では左に開きます。Esc で詳細を閉じ、もう一度押すと設定が閉じます。右上の × で直接閉じることもできます。

- 「Dictation」でマイク、貼り付け、音声エンジンの状態を確認できます。
- 「Shortcuts」のマイクは音声入力、スピーカーは読み上げのキーを示します。変更するときは「Shortcuts」を開き、キーの表示をクリックして新しい組み合わせを押します。Escか再クリックで取り消し、「Reset」で初期設定に戻せます。
- 「Pill & voice」でピルの色と読み上げの声・速度・音量を選びます。色見本の横のピルにカーソルを重ねると、マイクを使わずに口の動きを確認できます。右端のパレットで作った色は、別の色を選んだ後も色見本に残ります。
- 「Dictionary」で音声入力と読み上げに使う単語を管理します。
- 「Show in menu bar」は初期状態でオンです。オフにしても、画面下のピルを右クリックして「Settings」を選べます。
- 「Open at login」でログイン時の起動を切り替えます。
- 「Version」でバージョンと自動更新の設定を確認します。「Check for Updates…」で確認し、「Install」でダウンロード、「Relaunch」で再起動します。
- 「Check automatically」がオンなら約6時間ごとに確認します。「Install automatically」でバックグラウンド取得と終了時の更新を有効にできます。「Relaunch when locked」を追加でオンにすると、Macがロックされ、アプリの作業が終わっているときにアプリだけを再起動して更新します。初期設定はオフです。

メニューバー表示、ログイン時の起動、ヘルプ、ライセンス、終了は「General」にあります。ヘルプと終了はメニューバーや画面下のピルを右クリックしても選べます。

## ソースから実行する

Xcodeを用意し、リポジトリのルートで実行します。

```sh
make engine
make check
make run
```

`make engine` は音声エンジンを取得し、モデルがない場合だけNanoをダウンロードします。Standardを使う場合は初回に `NEE_MODEL=full make engine` を実行します。手持ちのモデルを使う場合は先に上記のフォルダに置いてください。

`make run` は開発版を起動します。`make install` は既存の `/Applications/nee.app` を開発版に置き換えます。

`Assets/Chibi/` に読み上げ用のモデル、辞書、実行ファイルを収録しています。通常のビルドで追加の準備は不要です。`make check` はこのフォルダを使って3声をテストします。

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

nee. 本体は [MIT](LICENSE) で公開しています。音声認識エンジンやモデルなどには、それぞれの[第三者ライセンス](THIRD_PARTY_NOTICES.md)が適用されます。

音声認識には [CrispASR](https://github.com/CrispStrobe/CrispASR) を使います。[Cohere Transcribe 2 Nano](https://huggingface.co/CohereLabs/cohere-transcribe-2.0-nano) と [Standard](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) は、選んだモデルのGGUF版を別途ダウンロードします。

読み上げには [chibi-tts](https://github.com/simulacra-inc/chibi-tts)、[chibi-yomi](https://github.com/simulacra-inc/chibi-yomi)、[chibi-runtime](https://github.com/simulacra-inc/chibi-runtime) を同梱しています。chibi-tts に追加学習で nee の声を加え、4ビットに量子化しました。

Cohere の上記2モデルと chibi の各コンポーネントには [Apache License 2.0](Assets/Chibi/LICENSE) が適用されます。
