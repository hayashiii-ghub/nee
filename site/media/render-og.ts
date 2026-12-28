import { siteCopy } from "../src/copy";
const lang = new URLSearchParams(location.search).get("lang") === "ja" ? "ja" : "en";
document.documentElement.lang = lang;
document.querySelector("h1")!.textContent = siteCopy[lang].meta.cardTitle;
document.querySelector(".transcript")!.textContent = lang === "ja" ? "おはよう" : "Good morning";
const wave = document.querySelector(".speech")!;
for (const height of [15, 37, 68, 126, 89, 43, 64, 101, 58, 31, 15]) {
  const bar = document.createElement("i");
  bar.style.height = height + "px";
  wave.append(bar);
}
