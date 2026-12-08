# nee

話した言葉を、いま使っているアプリにそのまま入力するmacOSの小さなアプリ。
文字起こしはMacの中で行います。

macOS 26以降・Apple Silicon。

## アプリを受け取ったとき

`nee.app` を「アプリケーション」に移したら、Macを操作できるAIに次の文を渡してください。

> nee の音声モデルをセットアップして。`~/Library/Application Support/nee/models/` にモデルがなければ、[Cohere Transcribe 2 のモデル（約2.3GB）](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/main/cohere-transcribe-2-q8_0.gguf) をダウンロードして、取得完了後に `cohere-transcribe-2-q8_0.gguf` としてそのフォルダに置いて。nee を起動し直し、ローカルエンジンの `http://127.0.0.1:8793/health` が応答することを確認して。

## ソースからのインストール

1. `make engine` で文字起こしエンジンとモデル（約2.3GB）を取得します。
2. `make install` で `/Applications/nee.app` を作って起動します。

## 使い方

初回はマイクを許可します。自動貼り付けは、ダッシュボードの「許可設定を開く」からアクセシビリティの「nee」をオンにします。

画面下の小さなピルを押すか、録音ショートカット（初期値は **Option + Space**）で話します。
押している間だけ録音し、離すと文字になります。短く押した場合は、もう一度押すまで録音が続きます。

待機中のピルにポインタを乗せると、横に広がって口が少し開きます。録音中はその幅のまま、声に合わせて小さく開閉します。
メニューバーのピルの印から「ダッシュボードを開く」を選ぶと、録音と自動貼り付けの準備状態を確認できます。「ログイン時に起動」をオンにすると、次のログインから nee が起動します。「?」はこの使い方とモデルの準備手順を開きます。「設定」の色見本を押すと、ピルの色を淡いピンク・ローズピンク・ナチュラルローズ・モーヴ・バイオレットから選べます。右端のカラーピッカーで好きな色を作れます。作った色は見本に残り、標準色に切り替えた後も選び直せます。録音ショートカットは現在のキー表示をクリックし、新しい組み合わせを押して変更します（Esc でキャンセル）。

文字起こしは[Cohere Transcribe 2](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)（Apache 2.0）を[CrispASR](https://github.com/CrispStrobe/CrispASR)（MIT）で動かしています。
開発の手順は[AGENTS.md](AGENTS.md)へ。
