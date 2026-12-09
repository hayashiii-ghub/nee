import { siteCopy, siteLanguageStorageKey, type SiteLanguage } from "./copy";
import {
  defaultPreviewState,
  pillTints,
  renderInteractivePreview,
  renderPage,
  type PreviewState,
} from "./render";
import "./styles/global.css";
import "./styles/nee.css";
import "./styles/preview.css";

let language: SiteLanguage = "en";
let temporaryLanguage: SiteLanguage | undefined;
let copyRevision = 0;
let preview: PreviewState = defaultPreviewState;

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
    language = next;
    copyRevision++;
    if (page) page.outerHTML = renderPage(language, preview);
    restoreFocus(focus);
  }
  updateMetadata();
}

function updatePreview(next: PreviewState) {
  const focus = focusedButton();
  preview = next;
  const element = document.querySelector<HTMLElement>('[data-preview-variant="interactive"]');
  if (element) element.outerHTML = renderInteractivePreview(language, preview);
  restoreFocus(focus);
}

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
    case "preview-phase": {
      const phase = button.dataset.phase;
      if (phase === "waiting" || phase === "recording" || phase === "typed")
        updatePreview({ ...preview, phase });
      break;
    }
    case "preview-tint": {
      const tint = Number(button.dataset.tint);
      if (tint in pillTints) updatePreview({ ...preview, tint });
      break;
    }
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
