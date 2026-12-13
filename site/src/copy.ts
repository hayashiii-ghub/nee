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
        "Hold Option + N or the pill and speak. Release to type into the Mac app you’re using.",
      imageAlt: `${appName} Give your Mac a mouth. A rose-colored pill opens like a mouth.`,
    },
    skip: "Skip to content",
    primary: "Primary",
    home: `${appName} home`,
    languageLabel: "Display language",
    heroTitle: "Give your Mac a\u00a0mouth",
    downloadForMac: "Download for macOS",
    heroMeta: requirements,
    demo: {
      pill: "Press the pill to try the demo",
      shortcut: "Try the demo with Option + N",
      hint: "or press the pill",
      speaking: "Speaking",
      transcribing: "Transcribing",
      finish: "Finish speaking",
      sample: "Hey, where should we go tomorrow?",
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
    modelTitle: "Add the speech model",
    modelNote:
      "Cohere Transcribe 2 is a separate download (2.3 GB). Give the setup request to an AI assistant that can use your Mac.",
    agentSetupPrompt: `${repositoryUrl}\nRead this repository's README and set up the speech model for the installed app “${appName}”`,
    copySetupPrompt: "Copy setup request",
    setupPromptCopied: "Copied",
    setupPromptCopyFailed: "Couldn’t copy. See the user guide.",
    guideLabel: "User guide ↗",
  },
  ja: {
    meta: {
      title: appName,
      description: "Option + N かピルを押して話すと、いま使っているMacのアプリに文字が入ります。",
      imageAlt: `${appName} Macに、口を。ローズ色のピルが口のように開いています。`,
    },
    skip: "本文へ移動",
    primary: "メインナビゲーション",
    home: `${appName} ホーム`,
    languageLabel: "表示言語",
    heroTitle: "Macに、口を。",
    downloadForMac: "macOS用をダウンロード",
    heroMeta: requirements,
    demo: {
      pill: "ピルを押してデモを試す",
      shortcut: "Option + N でデモを試す",
      hint: "またはピルを押す",
      speaking: "話しています",
      transcribing: "文字にしています",
      finish: "話し終える",
      sample: "ねえ、明日どこ行く？",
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
    modelTitle: "音声モデルを入れる",
    modelNote:
      "Cohere Transcribe 2（約2.3GB）は別に取得します。Macを操作できるAIに、下の依頼文を渡してください。",
    agentSetupPrompt: `${repositoryUrl}\nこのリポジトリのREADMEを読んで、インストール済みの「${appName}」の音声モデルをセットアップして。`,
    copySetupPrompt: "設定依頼文をコピー",
    setupPromptCopied: "コピーしました",
    setupPromptCopyFailed: "コピーできませんでした。「使い方」をご確認ください。",
    guideLabel: "使い方 ↗",
  },
} as const;
