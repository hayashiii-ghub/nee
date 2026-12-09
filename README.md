# nee

話した言葉を、いま使っているアプリにそのまま入力するmacOSの小さなアプリ。
文字起こしはMacの中で行います。

macOS 26以降・Apple Silicon。
[サイト](https://nee.shigoto.dev) · [ダウンロード](https://github.com/hayashiii-ghub/nee/releases/latest)

## アプリを受け取ったとき

[ダウンロード](https://github.com/hayashiii-ghub/nee/releases/latest)した `nee-macos.zip` を開き、`nee.app` を「アプリケーション」に移して起動します。
Appleの公証は未対応です。初回起動がブロックされた場合は、信頼できる配布版か確かめて、macOSの**プライバシーとセキュリティ → このまま開く**を使います。

音声モデル（約2.3GB）はアプリに含まれません。Macを操作できるAIに次の文を渡してください。

> nee の音声モデルをセットアップして。`~/Library/Application Support/nee/models/` にモデルがなければ、[Cohere Transcribe 2 のモデル（約2.3GB）](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q8_0.gguf) をダウンロードして、取得完了後に `cohere-transcribe-2-q8_0.gguf` としてそのフォルダに置いて。nee を起動し直し、ローカルエンジンの `http://127.0.0.1:8793/health` が応答することを確認して。

## ソースからのインストール

1. `make engine` で文字起こしエンジンとモデル（約2.3GB）を取得します。
2. `make install` で `/Applications/nee.app` を作って起動します。

## 使い方

初回はマイクを許可します。自動貼り付けは、設定パネルの「Pasting」にある「Open Settings」からアクセシビリティの「nee」をオンにします。

画面下の小さなピルを押すか、録音ショートカット（初期値は **Option + Space**）で話します。
押している間だけ録音し、離すと文字になります。短く押した場合は、もう一度押すまで録音が続きます。

待機中のピルにポインタを乗せると、横に広がって口が少し開きます。録音中はその幅のまま、声に合わせて小さく開閉します。
うまくいかなかったときは、ピルの上に理由が数秒出ます。

メニューバーのピルの印から「Settings」を選ぶと設定パネルが開き、次のことができます。

- 録音と自動貼り付けの準備状態を確認する
- ピルの色を選ぶ（色見本から選ぶか、右端のカラーピッカーで作る。作った色は見本に残ります）
- 録音ショートカットを変える（キー表示をクリックして新しい組み合わせを押す。Esc でキャンセル）
- 「Open at login」をオンにする
- 「Updates…」で新しい版を確かめる
- 「?」でこの使い方とモデルの準備手順を開く

文字起こしは[Cohere Transcribe 2](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)（Apache 2.0）を[CrispASR](https://github.com/CrispStrobe/CrispASR)（MIT）で動かしています。
開発の手順は[AGENTS.md](AGENTS.md)へ。

[MIT](LICENSE) · [第三者ライセンス](THIRD_PARTY_NOTICES.md)
