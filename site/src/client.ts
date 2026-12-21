import { readingSample, siteCopy, voices } from "./copy";
import { bindLanguage, language } from "./language";
import { renderPage } from "./render";
import "./styles/global.css";
import "./styles/nee.css";
import "./styles/preview.css";

let voice: string = voices[0];
let playing: { button: HTMLButtonElement; audio: HTMLAudioElement } | undefined;
let demoTimer: number | undefined;
let press: { source: number | "shortcut"; start: number } | undefined;

bindLanguage((next) => {
  window.clearTimeout(demoTimer);
  press = undefined;
  stopReading();
  const tint = document.querySelector<HTMLInputElement>('input[name="tint"]:checked')?.value;
  return renderPage(next, tint);
});

function showDemo(
  state: "rest" | "speaking" | "transcribing" | "done" | "loading" | "reading" | "unavailable",
) {
  const demo = document.querySelector<HTMLElement>(".voiceDemo")!;
  const copy = siteCopy[language].demo;
  window.clearTimeout(demoTimer);
  demo.dataset.state = state;
  const text = demo.querySelector<HTMLElement>(".demoText")!;
  text.lang = state === "reading" ? "ja" : language;
  text.textContent = { ...copy, rest: "", done: copy.sample, reading: readingSample }[state];
  const read = demo.querySelector('[data-action="read"]')!;
  read.setAttribute("aria-label", playing ? copy.stopReading : copy.readShortcut);
  for (const button of demo.querySelectorAll<HTMLButtonElement>(
    '[data-action="demo"], [data-action="shortcut"]',
  )) {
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
  stopReading();
  showDemo("speaking");
  if (source === undefined) promptToFinish();
  else press = { source, start: performance.now() };
}

function promptToFinish() {
  document.querySelector(".voiceDemo .demoText")!.textContent = siteCopy[language].demo.stop;
}

function releaseDemo(source: number | "shortcut") {
  if (press?.source !== source) return;
  // Match Dictation.tapThreshold so a tap stays latched until the next press.
  if (performance.now() - press.start < 350) promptToFinish();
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
  const button = event.target.closest('[data-action="demo"], [data-action="shortcut"]');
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
    event.code !== "KeyN" ||
    !event.altKey ||
    event.ctrlKey ||
    event.metaKey ||
    event.isComposing ||
    event.defaultPrevented ||
    (event.target instanceof Element &&
      event.target.closest('input:not([type="radio"]), textarea, [contenteditable]'))
  )
    return;
  const rect = document.querySelector(".speakButton")?.getBoundingClientRect();
  if (!rect || rect.bottom <= 0 || rect.top >= window.innerHeight) return;
  event.preventDefault();
  if (event.repeat) return;
  if (event.shiftKey) toggleReading();
  else startDemo("shortcut");
});
document.addEventListener("keyup", (event) => {
  if (event.code === "KeyN" || event.key === "Alt") releaseDemo("shortcut");
});

function stopReading() {
  if (!playing) return;
  const { button, audio } = playing;
  playing = undefined;
  button.setAttribute("aria-pressed", "false");
  audio.pause();
  audio.currentTime = 0;
}

function toggleReading(
  button = document.querySelector<HTMLButtonElement>(`[data-voice="${voice}"]`)!,
) {
  if (press) return;
  const sameVoice = playing?.button === button;
  stopReading();
  if (sameVoice) {
    showDemo("rest");
    return;
  }
  const audio = button.querySelector("audio")!;
  const sample = { button, audio };
  playing = sample;
  voice = button.dataset.voice!;
  button.setAttribute("aria-pressed", "true");
  showDemo("loading");

  // A previous play() may reject after another voice has already started.
  function finish(failed: boolean) {
    if (playing !== sample) return;
    stopReading();
    showDemo(failed ? "unavailable" : "rest");
  }
  audio.onended = () => finish(false);
  audio.onerror = () => finish(true);
  audio.onplaying = () => {
    if (playing === sample) showDemo("reading");
  };
  audio.onpause = () => {
    if (audio.paused) finish(false);
  };
  if (audio.error) audio.load();
  void audio.play().catch(() => finish(true));
}

window.addEventListener("pagehide", () => {
  if (playing) {
    stopReading();
    showDemo("rest");
  }
});

document.addEventListener("click", (event) => {
  const target = event.target;
  const button =
    target instanceof Element ? target.closest<HTMLButtonElement>("button[data-action]") : null;
  if (!button) return;
  switch (button.dataset.action) {
    case "demo":
    case "shortcut":
      // Pointer presses already ran on pointerdown. Keep keyboard and assistive clicks.
      if (event.detail === 0) startDemo();
      break;
    case "read":
      toggleReading();
      break;
    case "sample":
      toggleReading(button);
      break;
  }
});
