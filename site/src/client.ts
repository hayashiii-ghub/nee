import { siteCopy, siteLanguageStorageKey, type SiteLanguage } from "./copy";
import { renderPage } from "./render";
import "./styles/global.css";
import "./styles/nee.css";
import "./styles/preview.css";

let language: SiteLanguage = "en";
let temporaryLanguage: SiteLanguage | undefined;
let copyRevision = 0;
let demoTimer: number | undefined;
let press: { source: number | "shortcut"; start: number } | undefined;

function preferredLanguage(): SiteLanguage {
  if (temporaryLanguage) return temporaryLanguage;
  try {
    const stored = localStorage.getItem(siteLanguageStorageKey);
    if (stored === "en" || stored === "ja") return stored;
  } catch {
    // Browser language remains available when storage is blocked.
  }
  return (navigator.languages[0] || navigator.language || "en").toLowerCase().startsWith("ja")
    ? "ja"
    : "en";
}

function updateMetadata() {
  const meta = siteCopy[language].meta;
  document.documentElement.lang = language;
  document.title = meta.title;
  const values = [
    ['meta[name="description"]', meta.description],
    ['meta[property="og:title"]', meta.title],
    ['meta[property="og:description"]', meta.description],
    ['meta[property="og:image:alt"]', meta.imageAlt],
    ['meta[name="twitter:title"]', meta.title],
    ['meta[name="twitter:description"]', meta.description],
    ['meta[name="twitter:image:alt"]', meta.imageAlt],
  ] as const;
  for (const [selector, value] of values) {
    document.querySelector(selector)?.setAttribute("content", value);
  }
}

// Keep focus when translated or updated markup is replaced, including keyboard-only use.
function focusedButton(): string | undefined {
  const active = document.activeElement;
  if (!(active instanceof HTMLButtonElement) || !active.dataset.action) return;
  return Object.entries(active.dataset)
    .map(([name, value]) => `[data-${name}="${value}"]`)
    .join("");
}

function restoreFocus(selector: string | undefined) {
  if (selector)
    document.querySelector<HTMLButtonElement>(`button${selector}`)?.focus({ preventScroll: true });
}

function updateLanguage(next: SiteLanguage) {
  if (next !== language) {
    const focus = focusedButton();
    const page = document.querySelector<HTMLElement>("[data-page]");
    window.clearTimeout(demoTimer);
    press = undefined;
    language = next;
    copyRevision++;
    if (page) {
      const tint = page.querySelector<HTMLInputElement>('input[name="tint"]:checked')?.value;
      page.outerHTML = renderPage(language, tint);
    }
    restoreFocus(focus);
  }
  updateMetadata();
}

function showDemo(state: "rest" | "speaking" | "transcribing" | "done") {
  const demo = document.querySelector<HTMLElement>(".voiceDemo")!;
  const copy = siteCopy[language].demo;
  window.clearTimeout(demoTimer);
  demo.dataset.state = state;
  demo.querySelector(".demoText")!.textContent =
    state === "done" ? copy.sample : state === "rest" ? "" : copy[state];
  for (const button of demo.querySelectorAll("button")) {
    const label = button.dataset.action === "shortcut" ? copy.shortcut : copy.pill;
    button.setAttribute("aria-label", state === "speaking" ? copy.finish : label);
    button.setAttribute("aria-disabled", String(state === "transcribing"));
  }
  if (state === "transcribing") {
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    demoTimer = window.setTimeout(() => showDemo("done"), reduced ? 350 : 900);
  }
}

function startDemo(source?: number | "shortcut") {
  const state = document.querySelector<HTMLElement>(".voiceDemo")?.dataset.state;
  if (press || state === "transcribing") return;
  if (state === "speaking") {
    showDemo("transcribing");
    return;
  }
  showDemo("speaking");
  if (source === undefined) playSample();
  else press = { source, start: performance.now() };
}

function playSample() {
  const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  demoTimer = window.setTimeout(() => showDemo("transcribing"), reduced ? 600 : 1960);
}

function releaseDemo(source: number | "shortcut") {
  if (press?.source !== source) return;
  // Match Dictation.tapThreshold. A single tap also finishes the sample on its own.
  if (performance.now() - press.start < 350) playSample();
  else showDemo("transcribing");
  press = undefined;
}

function cancelPress() {
  if (!press) return;
  press = undefined;
  showDemo("rest");
}

document.addEventListener("pointerdown", (event) => {
  if (event.button !== 0 || !event.isPrimary || !(event.target instanceof Element)) return;
  const button = event.target.closest(".voiceDemo button");
  if (!button) return;
  button.setPointerCapture(event.pointerId);
  startDemo(event.pointerId);
});
document.addEventListener("pointerup", (event) => releaseDemo(event.pointerId));
document.addEventListener("pointercancel", (event) => {
  if (press?.source === event.pointerId) cancelPress();
});
window.addEventListener("blur", cancelPress);

document.addEventListener("keydown", (event) => {
  if (
    event.code !== "KeyV" ||
    !event.altKey ||
    event.ctrlKey ||
    event.metaKey ||
    event.shiftKey ||
    event.isComposing ||
    event.defaultPrevented ||
    (event.target instanceof Element &&
      event.target.closest('input:not([type="radio"]), textarea, [contenteditable]'))
  )
    return;
  const rect = document.querySelector(".speakButton")?.getBoundingClientRect();
  if (!rect || rect.bottom <= 0 || rect.top >= window.innerHeight) return;
  event.preventDefault();
  if (!event.repeat) startDemo("shortcut");
});
document.addEventListener("keyup", (event) => {
  if (event.code === "KeyV" || event.key === "Alt") releaseDemo("shortcut");
});

async function copySetupRequest() {
  const revision = ++copyRevision;
  const copy = siteCopy[language];
  let message: string;
  try {
    await navigator.clipboard.writeText(copy.agentSetupPrompt);
    message = copy.setupPromptCopied;
  } catch {
    message = copy.setupPromptCopyFailed;
  }
  if (revision === copyRevision) {
    const status = document.querySelector<HTMLElement>("[data-copy-status]");
    if (status) status.textContent = message;
  }
}

document.addEventListener("click", (event) => {
  const target = event.target;
  const button =
    target instanceof Element ? target.closest<HTMLButtonElement>("button[data-action]") : null;
  if (!button) return;
  switch (button.dataset.action) {
    case "language": {
      const next = button.dataset.language;
      if (next !== "en" && next !== "ja") return;
      try {
        localStorage.setItem(siteLanguageStorageKey, next);
        temporaryLanguage = undefined;
      } catch {
        temporaryLanguage = next;
      }
      updateLanguage(preferredLanguage());
      break;
    }
    case "demo":
    case "shortcut":
      // Pointer presses already ran on pointerdown. Keep keyboard and assistive clicks.
      if (event.detail === 0) startDemo();
      break;
    case "copy-setup":
      void copySetupRequest();
      break;
  }
});

window.addEventListener("storage", (event) => {
  if (event.key === null || event.key === siteLanguageStorageKey)
    updateLanguage(preferredLanguage());
});
updateLanguage(preferredLanguage());
