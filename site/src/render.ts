import { siteCopy, type SiteLanguage } from "./copy";

export type PreviewPhase = "waiting" | "recording" | "typed";
export type PreviewState = { phase: PreviewPhase; tint: number };

// The app's own swatches, in its order (Sources/Nee/PillTint.swift).
export const pillTints = ["#ffb3cc", "#d48596", "#a95660", "#a66ca7", "#a281ee"] as const;
export const defaultPreviewState: PreviewState = { phase: "recording", tint: 2 };

const previewPhases = ["waiting", "recording", "typed"] as const;
const repositoryUrl = "https://github.com/hayashiii-ghub/nee";
const releasesUrl = `${repositoryUrl}/releases`;
const downloadUrl = `${releasesUrl}/latest/download/nee-macos.zip`;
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

function renderMark(width: number, alt: string): string {
  const height = Math.round((width * 11) / 32);
  return `<img src="/nee/nee-mark.svg" alt="${escapeHtml(alt)}" width="${width}" height="${height}" decoding="async">`;
}

function renderHeadline(lines: readonly (readonly string[])[]): string {
  return lines
    .map(
      (line) =>
        `<span class="heroLine">${line.map((phrase) => `<span class="heroPhrase">${escapeHtml(phrase)}</span>`).join("")}</span>`,
    )
    .join("");
}

function renderPill(phase: PreviewPhase): string {
  return `<span class="pill" data-phase="${phase === "recording" ? "recording" : "waiting"}" aria-hidden="true"><span class="pillSlot"></span></span>`;
}

function renderTextWindow(language: SiteLanguage, typed: boolean): string {
  const copy = siteCopy[language].preview;
  return [
    '<div class="textWindow">',
    `<div class="miniWindowBar"><i></i><i></i><i></i><span>${escapeHtml(copy.windowTitle)}</span></div>`,
    `<p class="typedText">${typed ? escapeHtml(copy.sampleText) : ""}<span class="caret" aria-hidden="true"></span></p>`,
    "</div>",
  ].join("");
}

function renderFolderIcon(): string {
  return '<svg class="folderIcon" viewBox="0 0 28 28" fill="none" aria-hidden="true"><path d="M3 8a2 2 0 0 1 2-2h6l3 3h9a2 2 0 0 1 2 2v11H3V8Z"></path></svg>';
}

function renderWorkflow(language: SiteLanguage): string {
  const copy = siteCopy[language];
  const { flow } = copy;
  const arrow = '<span class="journeyArrow" aria-hidden="true">→</span>';
  return `<section class="section workflow" id="how" aria-label="${escapeHtml(copy.howLabel)}">
    <article class="journey">
      <h2>${escapeHtml(flow.title)}</h2>
      <div class="journeyTrack">
        <div class="journeyStop"><div class="keyScene"><kbd>⌥</kbd><kbd class="wideKey">Space</kbd></div><p class="stopLabel">${escapeHtml(flow.hold)}</p></div>
        ${arrow}<div class="journeyStop"><div class="speakScene">${renderPill("recording")}</div><p class="stopLabel">${escapeHtml(flow.speak)}</p></div>
        ${arrow}<div class="journeyStop"><div class="typedScene">${renderTextWindow(language, true)}</div><p class="stopLabel">${escapeHtml(flow.typed)}</p></div>
      </div>
      <p class="flowNote">${escapeHtml(flow.tapNote)}</p>
    </article>
    <ul class="storageFacts">${flow.facts.map((label) => `<li><span aria-hidden="true">✓</span>${escapeHtml(label)}</li>`).join("")}</ul>
  </section>`;
}

export function renderDesktopPreview(
  language: SiteLanguage,
  state: PreviewState = defaultPreviewState,
): string {
  const tint = pillTints[state.tint] ?? pillTints[defaultPreviewState.tint];
  return [
    `<div class="stage macDesktop" style="--pill: ${tint}">`,
    '<div class="desktopScreen">',
    '<img class="desktopBackdrop" src="/nee/mac-desktop-scene.jpg" width="1643" height="957" alt="" fetchpriority="high">',
    '<span class="desktopMenuMark" aria-hidden="true"><svg viewBox="0 0 32 32"><rect x="1.25" y="1.25" width="29.5" height="29.5" rx="6.5" fill="none" stroke="currentColor" stroke-width="2.5"/><path fill="currentColor" fill-rule="evenodd" d="M9.2 16.8h13.6a3.8 3.8 0 0 1 0 7.6H9.2a3.8 3.8 0 0 1 0-7.6z M11.6 19.7h8.8a0.9 0.9 0 0 1 0 1.8h-8.8a0.9 0.9 0 0 1 0-1.8z"/></svg></span>',
    `<div class="desktopWindow">${renderTextWindow(language, state.phase === "typed")}</div>`,
    `<div class="desktopPill">${renderPill(state.phase)}</div>`,
    "</div></div>",
  ].join("");
}

export function renderInteractivePreview(language: SiteLanguage, state: PreviewState): string {
  const copy = siteCopy[language].preview;
  return [
    `<div class="preview" data-preview-variant="interactive" data-phase="${state.phase}" lang="${escapeHtml(language)}">`,
    renderDesktopPreview(language, state),
    '<div class="previewControls">',
    `<div class="segmented" role="group" aria-label="${escapeHtml(copy.contents)}">`,
    ...previewPhases.map(
      (phase) =>
        `<button type="button" aria-pressed="${state.phase === phase ? "true" : "false"}" data-action="preview-phase" data-phase="${phase}">${escapeHtml(copy[phase])}</button>`,
    ),
    "</div>",
    `<div class="swatches" role="group" aria-label="${escapeHtml(copy.tintLabel)}">`,
    ...pillTints.map(
      (tint, index) =>
        `<button class="swatch" type="button" style="--swatch: ${tint}" aria-label="${escapeHtml(copy.tints[index]!)}" aria-pressed="${state.tint === index ? "true" : "false"}" data-action="preview-tint" data-tint="${index}"></button>`,
    ),
    "</div>",
    "</div>",
    `<p class="demoNote">${escapeHtml(copy.demoNote)}</p>`,
    "</div>",
  ].join("");
}

export function renderPage(
  language: SiteLanguage,
  state: PreviewState = defaultPreviewState,
): string {
  const copy = siteCopy[language];
  return [
    `<div class="page" lang="${escapeHtml(language)}" data-page>`,
    `<a class="skipLink" href="#content">${escapeHtml(copy.skip)}</a>`,
    `<nav class="navPill" aria-label="${escapeHtml(copy.primary)}">`,
    `<a class="brand" href="#top"><img src="/nee/nee-wordmark.svg" alt="${escapeHtml(copy.home)}" width="66" height="44" decoding="async"></a>`,
    `<a class="navHow" href="#how">${escapeHtml(copy.navHow)}</a>`,
    `<a href="${escapeHtml(repositoryUrl)}">GitHub</a>`,
    `<div class="languageSwitch" role="group" aria-label="${escapeHtml(copy.languageLabel)}">`,
    `<button class="languageButton" type="button" lang="ja" aria-label="日本語" aria-pressed="${language === "ja" ? "true" : "false"}" data-action="language" data-language="ja">JA</button>`,
    `<button class="languageButton" type="button" lang="en" aria-label="English" aria-pressed="${language === "en" ? "true" : "false"}" data-action="language" data-language="en">EN</button>`,
    "</div></nav>",
    '<main id="content"><section class="hero" id="top" aria-labelledby="nee-title">',
    `<div class="heroCopy"><h1 id="nee-title">${renderHeadline(copy.heroTitle)}</h1>`,
    `<p class="heroSubtitle">${copy.heroSubtitle.map((line) => `<span>${escapeHtml(line)}</span>`).join("")}</p>`,
    '</div><div class="heroDownload">',
    `<div class="heroActions"><a class="button buttonPrimary" href="#install">${escapeHtml(copy.downloadForMac)}</a></div>`,
    `<p class="heroMeta">${escapeHtml(copy.heroMeta)}</p></div>`,
    "</section>",
    `<section class="showcaseSection" aria-label="${escapeHtml(copy.showcaseLabel)}"><div class="showcaseFrame">${renderInteractivePreview(language, state)}</div></section>`,
    renderWorkflow(language),
    '<section class="section installSection" id="install" aria-labelledby="install-title"><div class="sectionNarrow">',
    `<p class="eyebrow">${escapeHtml(copy.installEyebrow)}</p><h2 id="install-title">${escapeHtml(copy.installTitle)}</h2>`,
    `<ol class="visualSetup"><li><div class="installDiagram">${renderMark(72, "nee")}<span class="installArrow" aria-hidden="true">→</span><div class="applicationsFolder">${renderFolderIcon()}<span>Applications</span></div></div><h3><span>01</span>${escapeHtml(copy.flow.installApp)}</h3></li><li><div class="modelDiagram"><div class="miniWindowBar"><i></i><i></i><i></i><span>nee</span></div><div class="modelContent"><span>${escapeHtml(copy.modelName)}</span><span class="modelSize">2.3 GB</span></div><div class="modelSource">Cohere Transcribe 2</div></div><h3><span>02</span>${escapeHtml(copy.flow.installModel)}</h3></li></ol>`,
    `<div class="installBar"><div class="installName">${renderMark(44, copy.markAlt)}<span>${escapeHtml(copy.installName)}</span></div><a class="button buttonPrimary" href="${escapeHtml(downloadUrl)}">${escapeHtml(copy.downloadZip)}</a></div>`,
    `<p class="installMeta">${escapeHtml(copy.installMeta)}</p><p class="installNote">${escapeHtml(copy.installNote)}</p>`,
    '<div class="setupActions">',
    `<button class="setupCopyButton" type="button" data-action="copy-setup">${escapeHtml(copy.copySetupPrompt)}</button>`,
    '<p class="copyStatus" role="status" data-copy-status></p>',
    "</div>",
    `<a class="guideLink" href="${escapeHtml(`${repositoryUrl}#readme`)}">${escapeHtml(copy.guideLabel)}</a>`,
    "</div></section>",
    "</main>",
    `<footer class="footer"><div class="footerMeta">${renderMark(32, "")}<img src="/nee/nee-wordmark.svg" alt="nee" width="36" height="24" decoding="async"><span class="dot"></span><span>${escapeHtml(copy.openSource)}</span></div>`,
    `<div class="footerLinks"><a href="${escapeHtml(repositoryUrl)}">GitHub</a><a href="${escapeHtml(releasesUrl)}">${escapeHtml(copy.releases)}</a><a href="${escapeHtml(`${repositoryUrl}/issues`)}">${escapeHtml(copy.issues)}</a></div></footer>`,
    "</div>",
  ].join("");
}
