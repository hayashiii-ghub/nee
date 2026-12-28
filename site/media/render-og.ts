import { siteCopy } from "../src/copy";
const lang = new URLSearchParams(location.search).get("lang") === "ja" ? "ja" : "en";
document.documentElement.lang = lang;
document.querySelector("h1")!.textContent = siteCopy[lang].meta.cardTitle;
document.querySelector(".transcript")!.textContent = lang === "ja" ? "おはよう" : "Good morning";
const wave = document.querySelector(".speech")!;
for (const height of [13, 31, 58, 108, 76, 36, 55, 86, 50, 27, 13]) {
  const bar = document.createElement("i");
  bar.style.height = height + "px";
  wave.append(bar);
}
