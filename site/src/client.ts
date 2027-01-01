import { bindTour } from "./tour";
import { bindLaunchGuide } from "./launch";
import { shorts, siteCopy } from "./copy";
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

let shortIndex = 0;
function bindShort() {
  const offer = document.querySelector<HTMLElement>(".shortOffer")!;
  const links = Array.from(offer.querySelectorAll<HTMLAnchorElement>(".shortLink"));
  const dialog = document.querySelector<HTMLDialogElement>("#shortPlayer")!;
  const player = dialog.querySelector(".shortVideo")!;
  const external = dialog.querySelector<HTMLAnchorElement>(".shortBar a")!;
  const dots = offer.querySelectorAll(".shortDots i");

  function play() {
    // The posters stay local. Only a request to play should connect to YouTube.
    const frame = document.createElement("iframe");
    frame.title = shorts[shortIndex]![language];
    frame.allow = "autoplay; encrypted-media; picture-in-picture; fullscreen";
    frame.referrerPolicy = "strict-origin-when-cross-origin";
    frame.src = `https://www.youtube-nocookie.com/embed/${shorts[shortIndex]!.id}?playsinline=1&autoplay=1&rel=0`;
    player.replaceChildren(frame);
  }

  function select(step: number) {
    const focused = document.activeElement === links[shortIndex];
    shortIndex = (shortIndex + step + links.length) % links.length;
    const title = shorts[shortIndex]![language];
    links.forEach((link, i) => {
      link.dataset.layer = String((i - shortIndex + links.length) % links.length);
      link.inert = i !== shortIndex;
      dots[i]!.toggleAttribute("data-active", i === shortIndex);
    });
    external.href = links[shortIndex]!.href;
    dialog.setAttribute("aria-label", title);
    for (const surface of [offer, dialog]) {
      surface.querySelector(".shortStatus")!.textContent =
        `${shortIndex + 1} / ${links.length} · ${title}`;
    }
    if (focused) links[shortIndex]!.focus({ preventScroll: true });
    if (dialog.open) play();
  }

  select(0);
  for (const surface of [offer, dialog]) {
    surface.querySelectorAll<HTMLButtonElement>("[data-short-step]").forEach((button) => {
      button.addEventListener("click", () => select(Number(button.dataset.shortStep)));
    });
    surface.addEventListener("keydown", (event) => {
      if (event.altKey || event.metaKey || event.ctrlKey || event.shiftKey) return;
      if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return;
      event.preventDefault();
      select(event.key === "ArrowLeft" ? -1 : 1);
    });
    // Leave vertical scrolling, pinch zoom and YouTube's own player controls alone.
    let start: Touch | undefined;
    surface.addEventListener(
      "touchstart",
      (event) => {
        start = event.touches.length === 1 ? event.touches[0] : undefined;
      },
      { passive: true },
    );
    surface.addEventListener("touchcancel", () => {
      start = undefined;
    });
    surface.addEventListener(
      "touchend",
      (event) => {
        const end = event.changedTouches[0];
        if (!start || !end) return;
        const dx = end.clientX - start.clientX;
        const dy = end.clientY - start.clientY;
        start = undefined;
        // A short drag can still generate a click, even when it stops before the next card.
        if (Math.max(Math.abs(dx), Math.abs(dy)) < 10) return;
        if (event.cancelable) event.preventDefault();
        if (Math.abs(dx) >= 32 && Math.abs(dx) >= Math.abs(dy) * 1.5) select(dx < 0 ? 1 : -1);
      },
      { passive: false },
    );
  }

  offer.querySelector("[data-dismiss-short]")!.addEventListener("click", () => {
    document.body.setAttribute("data-short-dismissed", "");
    document.querySelector<HTMLElement>('.hero [data-launch="ai"]')?.focus({ preventScroll: true });
  });
  for (const link of links) {
    link.addEventListener("click", (event) => {
      if (!dialog.showModal || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey)
        return;
      event.preventDefault();
      stop();
      link.focus({ preventScroll: true });
      dialog.showModal();
      play();
    });
  }
  dialog.addEventListener("click", (event) => {
    if (event.target === dialog) dialog.close();
  });
  dialog.addEventListener("close", () => {
    if (dialog.open) return;
    player.replaceChildren();
    links[shortIndex]!.focus({ preventScroll: true });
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
