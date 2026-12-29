import { bindTour } from "./tour";
import { bindLaunchGuide } from "./launch";
import { shortId, siteCopy } from "./copy";
import { bindLanguage, language } from "./language";
import { agents, renderPage } from "./render";
import "./styles/global.css";
import "./styles/preview.css";
import "./styles/nee.css";
import "./styles/launch.css";
import "./styles/short.css";

// Keep a single Home Screen icon for clients that ignore media on apple-touch-icon links.
const touchIcon = document.querySelector<HTMLLinkElement>('link[rel="apple-touch-icon"]');
if (touchIcon && touchIcon.dataset.darkHref) {
  const light = touchIcon.href;
  const dark = touchIcon.dataset.darkHref;
  const appearance = matchMedia("(prefers-color-scheme: dark)");
  const updateIcon = () => {
    touchIcon.href = appearance.matches ? dark : light;
  };
  updateIcon();
  appearance.addEventListener("change", updateIcon);
}

const preview = document.querySelector(".related[data-preview]") !== null;
const steps = [750, 2700, 650, 1900, 3600, 4800];
const end = steps.length - 1;
let speaker = agents[0]![0];
function show(step: number, round: number) {
  speaker = agents[round % agents.length]![0];
  const tour = document.querySelector<HTMLElement>(".tour")!;
  if (step === end) delete tour.dataset.step;
  else tour.dataset.step = String(step);
  tour.querySelectorAll<HTMLElement>("[data-agent]").forEach((name, i) => {
    name.hidden = i % agents.length !== round % agents.length;
  });
}

const tour = bindTour(steps, show);

// A sample pins the pictured speaker until playback ends. The other three samples share the player.
let playing: { button: HTMLButtonElement; audio: HTMLAudioElement; panel: HTMLElement } | undefined;

function stop(message = "") {
  if (!playing) return;
  const { button, audio, panel } = playing;
  playing = undefined;
  audio.onplaying = audio.onended = audio.onpause = audio.onerror = null;
  audio.pause();
  audio.currentTime = 0;
  button.setAttribute("aria-pressed", "false");
  delete panel.dataset.playing;
  panel.querySelector(".failed")!.textContent = message;
  if (button.dataset.voice === "summary") tour.listen(false);
}

function listen(button: HTMLButtonElement) {
  const again = playing?.button === button;
  stop();
  if (again) return;
  const panel = button.closest<HTMLElement>(".voice, .voices")!;
  const summary = button.dataset.voice === "summary";
  if (summary) tour.listen(true);
  const audio = summary
    ? panel.querySelector<HTMLAudioElement>(`[data-summary="${speaker}"]`)!
    : (button.nextElementSibling as HTMLAudioElement);
  const current = { button, audio, panel };
  playing = current;
  button.setAttribute("aria-pressed", "true");
  panel.querySelector(".failed")!.textContent = "";
  audio.onplaying = () => {
    if (playing === current) panel.dataset.playing = "";
  };
  audio.onended = audio.onpause = () => {
    if (playing === current && audio.paused) stop();
  };
  const failed = () => {
    if (playing === current) stop(siteCopy[language].voices.failed);
  };
  if (audio.error) audio.load();
  audio.onerror = failed;
  void audio.play().catch(failed);
}

document.addEventListener("click", ({ target }) => {
  const button = target instanceof Element && target.closest<HTMLButtonElement>("[data-voice]");
  if (button) listen(button);
});
function bindShort() {
  const link = document.querySelector<HTMLAnchorElement>(".shortLink")!;
  const dialog = document.querySelector<HTMLDialogElement>("#shortPlayer")!;
  const player = dialog.querySelector(".shortVideo")!;
  document.querySelector("[data-dismiss-short]")!.addEventListener("click", () => {
    document.body.setAttribute("data-short-dismissed", "");
    document.querySelector<HTMLElement>('.hero [data-launch="ai"]')?.focus({ preventScroll: true });
  });
  link.addEventListener("click", (event) => {
    if (!dialog.showModal || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey)
      return;
    event.preventDefault();
    stop();
    link.focus({ preventScroll: true });
    dialog.showModal();
    // The poster stays local. Only a request to play should connect to YouTube.
    const frame = document.createElement("iframe");
    frame.title = dialog.getAttribute("aria-label")!;
    frame.allow = "autoplay; encrypted-media; picture-in-picture; fullscreen";
    frame.referrerPolicy = "strict-origin-when-cross-origin";
    frame.src = `https://www.youtube-nocookie.com/embed/${shortId}?playsinline=1&autoplay=1&rel=0`;
    player.replaceChildren(frame);
  });
  dialog.addEventListener("click", (event) => {
    if (event.target === dialog) dialog.close();
  });
  dialog.addEventListener("close", () => {
    if (!dialog.open) player.replaceChildren();
  });
}

addEventListener("pagehide", () => {
  stop();
  document.querySelector<HTMLDialogElement>("#shortPlayer[open]")?.close();
});
document.addEventListener("visibilitychange", () => {
  if (document.hidden) stop();
});

bindLaunchGuide();
bindLanguage(
  (next) => {
    stop();
    return renderPage(next, preview);
  },
  () => {
    tour.watch();
    bindShort();
  },
);
