export type SiteLanguage = "en" | "ja";

export const siteLanguageStorageKey = "nee-language";
export const repositoryUrl = "https://github.com/hayashiii-ghub/nee";
const appName = "nee.";
const requirements = "macOS 26+ · Apple Silicon";

export const siteCopy = {
  en: {
    meta: {
      title: appName,
      description:
        "Use Option + N or the pill to dictate on your Mac. Speech stays on your Mac. Hold to talk, or tap once to start and again to stop.",
      imageAlt: `${appName} Give your Mac a mouth. A rose-colored pill opens like a mouth.`,
    },
    skip: "Skip to content",
    primary: "Primary",
    home: `${appName} home`,
    languageLabel: "Display language",
    heroTitle: "Give your Mac a\u00a0mouth",
    lead: [
      "Dictate on your Mac. Your voice stays on it.",
      "Hold to talk, or tap to start and stop.",
    ],
    downloadForMac: "Download for macOS",
    heroMeta: requirements,
    demo: {
      pill: "Press the pill to try the demo",
      shortcut: "Try the demo with Option + N",
      hint: "or try the pill",
      speaking: "Speaking",
      stop: "Tap again to finish",
      transcribing: "Transcribing",
      finish: "Finish speaking",
      sample: "Can you shorten this paragraph?",
      colorLabel: "Pill color",
      colors: {
        blush: "Blush",
        rosePink: "Rose pink",
        rose: "Natural rose",
        mauve: "Mauve",
        violet: "Violet",
      },
    },
    setup: "Setup",
    installTitle: `Install ${appName}`,
    installNote: `Unzip and drag “${appName}” to Applications. Not notarized by Apple. macOS may ask for approval on first launch.`,
    downloadZip: "Download ZIP",
    modelTitle: "Choose a speech model",
    modelNote:
      "Add a CrispASR-compatible GGUF model, then allow the microphone in Status. Try Cohere Transcribe 2 (2.3 GB) or Cohere Transcribe 2 Nano (0.5 GB).",
    agentSetupPrompt: `${repositoryUrl}\nFollow the README to set up a speech model for the installed app “${appName}”. Keep any existing model. If none is installed, ask me whether to use my own model, Cohere Transcribe 2 (full), or Cohere Transcribe 2 Nano (nano). Verify the matching SHA-256 in script/fetch_engine.sh before installing a recommended download. Restart the app and check its /health endpoint.`,
    copySetupPrompt: "Copy setup request for AI",
    setupPromptCopied: "Copied",
    setupPromptCopyFailed: "Couldn’t copy. See the user guide.",
    guideLabel: "User guide ↗",
  },
  ja: {
    meta: {
      title: appName,
      description:
        "Option + N かピルを押して話すと、いま使っているアプリに文字が入ります。録音と文字起こしはMacの中で行います。",
      imageAlt: `${appName} Macに、口を。ローズ色のピルが口のように開いています。`,
    },
    skip: "本文へ移動",
    primary: "メインナビゲーション",
    home: `${appName} ホーム`,
    languageLabel: "表示言語",
    heroTitle: "Macに、口を。",
    lead: ["録音も文字起こしも、Macの中で。", "長押しで話すか、短く押して録音を開始・停止。"],
    downloadForMac: "macOS用をダウンロード",
    heroMeta: requirements,
    demo: {
      pill: "ピルを押してデモを試す",
      shortcut: "Option + N でデモを試す",
      hint: "またはピルで試す",
      speaking: "話しています",
      stop: "もう一度押すと終了します",
      transcribing: "文字にしています",
      finish: "話し終える",
      sample: "この段落、もう少し短くして。",
      colorLabel: "口の色",
      colors: {
        blush: "ブラッシュ",
        rosePink: "ローズピンク",
        rose: "ナチュラルローズ",
        mauve: "モーブ",
        violet: "バイオレット",
      },
    },
    setup: "セットアップ",
    installTitle: `${appName} を入れる`,
    installNote: `ZIPを開き、${appName} を「アプリケーション」に移します。Apple未公証のため、初回起動時に確認が出る場合があります。`,
    downloadZip: "ZIPをダウンロード",
    modelTitle: "音声モデルを選ぶ",
    modelNote:
      "CrispASR対応のGGUFモデルを入れ、「Status」でマイクを許可します。おすすめはCohere Transcribe 2（約2.3GB）か、軽量版のCohere Transcribe 2 Nano（約0.5GB）です。",
    agentSetupPrompt: `${repositoryUrl}\nREADMEに沿って、インストール済みの「${appName}」の音声モデルをセットアップして。既存のモデルがあればそのまま使って。なければ、手持ちのモデル、Cohere Transcribe 2（full）、Cohere Transcribe 2 Nano（nano）のどれを使うか私に聞いて。推奨モデルをダウンロードする場合は、script/fetch_engine.sh の該当するSHA-256と一致することを確認してから配置して。アプリを起動し直し、/health で動作を確認して。`,
    copySetupPrompt: "AIへの設定依頼文をコピー",
    setupPromptCopied: "コピーしました",
    setupPromptCopyFailed: "コピーできませんでした。「使い方」をご確認ください。",
    guideLabel: "使い方 ↗",
  },
} as const;
