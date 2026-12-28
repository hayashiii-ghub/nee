import { siteCopy } from "../src/copy";
const lang = new URLSearchParams(location.search).get("lang") === "ja" ? "ja" : "en";
document.documentElement.lang = lang;
document.querySelector("h1")!.textContent = siteCopy[lang].meta.cardTitle;
document.querySelector(".transcript")!.textContent = lang === "ja" ? "おはよう" : "Good morning";
const wave = document.querySelector(".speech")!;
for (const height of [
  10, 22, 14, 36, 67, 93, 59, 38, 20, 30, 52, 39, 21, 14, 29, 64, 83, 54, 23, 36, 14, 9,
]) {
  const bar = document.createElement("i");
  bar.style.height = height + "px";
  wave.append(bar);
}
