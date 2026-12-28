import { siteCopy } from "../src/copy";
const lang = new URLSearchParams(location.search).get("lang") === "ja" ? "ja" : "en";
document.documentElement.lang = lang;
const [first, second] = siteCopy[lang].meta.cardTitle;
const heading = document.querySelector("h1")!;
const line = document.createElement("span");
line.textContent = second;
heading.append(first, line);
document.querySelector(".transcript")!.textContent =
  lang === "ja" ? "明日の打ち合わせは、\n10時からです。" : "Tomorrow’s meeting\nstarts at 10.";
const wave = document.querySelector(".speech")!;
for (const height of [
  8, 14, 25, 13, 34, 58, 83, 52, 37, 19, 27, 51, 37, 23, 12, 19, 33, 69, 84, 65, 37, 21, 29, 14, 30,
  56, 45, 72, 49, 29, 11, 20, 9,
]) {
  const bar = document.createElement("i");
  bar.style.height = height + "px";
  wave.append(bar);
}
