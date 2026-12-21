import { readingSample, repositoryUrl, siteCopy, type SiteLanguage, voices } from "./copy";

const downloadUrl = `${repositoryUrl}/releases/latest/download/nee-macos.zip`;
const htmlEntities: Record<string, string> = {
  "&": "&amp;",
  "<": "&lt;",
  ">": "&gt;",
  '"': "&quot;",
  "'": "&#x27;",
};

// Text and quoted HTML attributes share the same escaping boundary.
export function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (character) => htmlEntities[character]!);
}

export const mouth =
  '<span class="lips" aria-hidden="true"><span class="gap"><i></i><i></i><i></i></span></span>';

function renderDemo(language: SiteLanguage, tint: string): string {
  const demo = siteCopy[language].demo;
  const swatches = Object.entries(demo.colors).map(
    ([key, name]) =>
      `<input type="radio" name="tint" value="${key}" aria-label="${escapeHtml(name)}" title="${escapeHtml(name)}"${key === tint ? " checked" : ""}>`,
  );
  return `<div class="voiceDemo" data-state="rest">
    <p class="demoText" role="status"></p>
    <button class="speakButton" type="button" data-action="demo" aria-label="${escapeHtml(demo.pill)}">
      ${mouth}
    </button>
    <div class="demoOptions">
      <div class="swatches" role="radiogroup" aria-label="${escapeHtml(demo.colorLabel)}">${swatches.join("")}</div>
      ${renderVoices(language)}
    </div>
    <div class="demoShortcuts">
      <button class="demoPrompt" type="button" data-action="shortcut" aria-keyshortcuts="Alt+N" aria-label="${escapeHtml(demo.shortcut)}">
        <kbd>⌥</kbd><kbd>N</kbd>
        <span>${escapeHtml(demo.hint)}</span>
      </button>
      <button class="demoPrompt" type="button" data-action="read" aria-keyshortcuts="Alt+Shift+N" aria-label="${escapeHtml(demo.readShortcut)}">
        <kbd>⌥</kbd><kbd>⇧</kbd><kbd>N</kbd>
        <span>${escapeHtml(demo.read)}</span>
      </button>
    </div>
  </div>`;
}

function renderVoices(language: SiteLanguage): string {
  const copy = siteCopy[language].voices;
  const samples = voices.map(
    (id) => `<button type="button" class="voiceSample" data-action="sample" data-voice="${id}"
      aria-label="${escapeHtml(`${copy.play} · ${id}`)}" title="${escapeHtml(copy[id])}" aria-describedby="transcript" aria-pressed="false">
      <svg viewBox="0 0 12 12" width="10" height="10" fill="currentColor" aria-hidden="true">
        <path d="M2 1.9a.8.8 0 0 1 1.2-.7l7.2 4.1a.8.8 0 0 1 0 1.4l-7.2 4.1a.8.8 0 0 1-1.2-.7Z"/>
        <rect x="1.5" y="1.5" width="9" height="9" rx="1.5"/>
      </svg>
      ${escapeHtml(id)}
      <audio preload="none" src="/nee/voice-${id}.mp3"></audio>
    </button>`,
  );
  return `<div class="samples" role="group" aria-label="${escapeHtml(copy.title)}">
    <span id="transcript" lang="ja" hidden>${escapeHtml(readingSample)}</span>
    ${samples.join("")}
  </div>`;
}

function renderSetup(language: SiteLanguage): string {
  const copy = siteCopy[language];
  return `<section id="install" class="setup" aria-label="${escapeHtml(copy.setup)}">
    <ol>
      <li>
        <h2>${escapeHtml(copy.installTitle)}</h2>
        <p>${escapeHtml(copy.installNote)}</p>
        <div class="installActions">
          <a href="${downloadUrl}">${escapeHtml(copy.downloadZip)} <span aria-hidden="true">↓</span></a>
          <details id="read-aloud">
            <summary>${escapeHtml(copy.readDetails)}</summary>
            <p>${escapeHtml(copy.readNote)}</p>
          </details>
        </div>
      </li>
      <li>
        <h2>${escapeHtml(copy.modelTitle)}</h2>
        <p>${escapeHtml(copy.modelNote)}</p>
      </li>
    </ol>
  </section>`;
}

export function renderPage(language: SiteLanguage, tint = "rose"): string {
  const copy = siteCopy[language];
  return [
    `<div class="page" lang="${escapeHtml(language)}" data-page>`,
    `<a class="skipLink" href="#content">${escapeHtml(copy.skip)}</a>`,
    `<nav class="navPill" aria-label="${escapeHtml(copy.primary)}">`,
    `<a class="brand" href="#"><img src="/nee/nee-wordmark.svg" alt="${escapeHtml(copy.home)}" width="66" height="44" decoding="async"></a>`,
    `<a href="${escapeHtml(repositoryUrl)}">GitHub</a>`,
    `<div class="languageSwitch" role="group" aria-label="${escapeHtml(copy.languageLabel)}">`,
    `<button class="languageButton" type="button" lang="ja" aria-label="日本語" aria-pressed="${language === "ja" ? "true" : "false"}" data-action="language" data-language="ja">JA</button>`,
    `<button class="languageButton" type="button" lang="en" aria-label="English" aria-pressed="${language === "en" ? "true" : "false"}" data-action="language" data-language="en">EN</button>`,
    "</div></nav>",
    '<main id="content"><section class="hero" id="top" aria-labelledby="nee-title">',
    `<div class="heroIntro"><h1 id="nee-title">${escapeHtml(copy.heroTitle)}</h1>
       <p class="lead">${copy.lead.map(escapeHtml).join("<br>")}</p></div>`,
    renderDemo(language, tint),
    `<div class="heroDownload">
      <a class="button" href="#install">
        <svg viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M10 2v10m-4-4 4 4 4-4M3 13v2.5A1.5 1.5 0 0 0 4.5 17h11a1.5 1.5 0 0 0 1.5-1.5V13"/></svg>
        ${escapeHtml(copy.downloadForMac)}
      </a>
      <p class="heroMeta">${escapeHtml(copy.heroMeta)}</p>
    </div>`,
    "</section>",
    renderSetup(language),
    "</main>",
    `<footer class="footer">
      <a class="brand" href="#"><img src="/nee/nee-wordmark.svg" alt="${escapeHtml(copy.home)}" width="36" height="24"></a>
      <a href="${repositoryUrl}">GitHub</a>
      <a href="${repositoryUrl}#セットアップ">${escapeHtml(copy.guideLabel)}</a>
    </footer>`,
    "</div>",
  ].join("");
}
