export type SiteLanguage = "en" | "ja";

export const siteLanguageStorageKey = "nee-language";
export const repositoryUrl = "https://github.com/hayashiii-ghub/nee";
const appName = "nee.";
const requirements = "macOS 26+ · Apple Silicon";
export const voices = ["nee", "nene", "neo"] as const;
export const readingSample = "選んだ文章を、この声で読み上げます。";

export const siteCopy = {
  en: {
    meta: {
      title: appName,
      description:
        "Dictate with Option + N or listen to selected text with Option + Shift + N. Three Japanese voices are included. Everything runs on your Mac.",
      imageAlt: `${appName} Give your Mac a mouth. A rose-colored pill opens like a mouth.`,
    },
    skip: "Skip to content",
    primary: "Primary",
    home: `${appName} home`,
    languageLabel: "Display language",
    heroTitle: "Give your Mac a\u00a0mouth",
    lead: ["Dictate in your favorite apps.", "Listen to text in three Japanese voices."],
    downloadForMac: "Download for macOS",
    heroMeta: requirements,
    demo: {
      pill: "Press the pill to try the demo",
      shortcut: "Dictate with Option + N in the demo",
      hint: "Dictate",
      read: "Read aloud",
      readShortcut: "Read aloud in Japanese with Option + Shift + N",
      stopReading: "Stop reading",
      loading: "Loading sample…",
      unavailable: "Couldn’t play the sample. Try again.",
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
    voices: {
      title: "Try the three Japanese voices",
      nee: "Clear and steady",
      nene: "Bright and high",
      neo: "Low and calm",
      play: "Play",
    },
    setup: "Setup",
    installTitle: `Install ${appName}`,
    installNote: `Unzip the download and drag ${appName} to Applications. Not notarized by Apple. macOS may ask for approval on first launch.`,
    readDetails: "Read selected text",
    readNote:
      "All three voices are included. Allow Accessibility in Status, select text in an app, then press Option + Shift + N to start or stop. Choose a voice in Customize.",
    downloadZip: "Download ZIP",
    modelTitle: "Set up dictation",
    modelNote: "For dictation, we recommend Cohere Transcribe 2 or Cohere Transcribe 2 Nano.",
    guideLabel: "User guide ↗",
  },
  ja: {
    meta: {
      title: appName,
      description:
        "Option + N で音声入力、Option + Shift + N で選択した文章を読み上げ。日本語の3つの声を収録。録音も文字起こしも読み上げもMacの中で行います。",
      imageAlt: `${appName} Macに、口を。ローズ色のピルが口のように開いています。`,
    },
    skip: "本文へ移動",
    primary: "メインナビゲーション",
    home: `${appName} ホーム`,
    languageLabel: "表示言語",
    heroTitle: "Macに、口を。",
    lead: ["話した言葉を、いつものアプリに入力。", "選んだ文章を、3つの声で読み上げ。"],
    downloadForMac: "macOS用をダウンロード",
    heroMeta: requirements,
    demo: {
      pill: "ピルを押してデモを試す",
      shortcut: "Option + N で音声入力を試す",
      hint: "音声入力",
      read: "読み上げ",
      readShortcut: "Option + Shift + N で読み上げを試す",
      stopReading: "読み上げを止める",
      loading: "音声を読み込んでいます…",
      unavailable: "再生できません。再度お試しください。",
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
    voices: {
      title: "日本語の声を試聴",
      nee: "くっきり、落ち着いた声",
      nene: "高く明るい声",
      neo: "低く穏やかな声",
      play: "試聴",
    },
    setup: "セットアップ",
    installTitle: `${appName} を入れる`,
    installNote: `ZIPを開き、${appName} を「アプリケーション」に移します。Apple未公証のため、初回起動時に確認が出る場合があります。`,
    readDetails: "読み上げの使い方",
    readNote:
      "「Status」でアクセシビリティを許可します。文章を選んで Option + Shift + N を押すと読み上げ、もう一度押すと止まります。3つの声は「Customize」で選べます。",
    downloadZip: "ZIPをダウンロード",
    modelTitle: "音声入力の準備",
    modelNote:
      "文字起こしには Cohere Transcribe 2 または Cohere Transcribe 2 Nano がおすすめです。",
    guideLabel: "使い方 ↗",
  },
} as const;
