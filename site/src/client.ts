import { bindTour } from "./tour";
import { bindLaunchGuide } from "./launch";
import { siteCopy } from "./copy";
import { bindLanguage, language } from "./language";
import { agents, renderPage } from "./render";
import "./styles/global.css";
import "./styles/preview.css";
import "./styles/nee.css";
import "./styles/launch.css";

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
addEventListener("pagehide", () => stop());
document.addEventListener("visibilitychange", () => {
  if (document.hidden) stop();
});

bindLaunchGuide();
bindLanguage((next) => {
  stop();
  return renderPage(next, preview);
}, tour.watch);
